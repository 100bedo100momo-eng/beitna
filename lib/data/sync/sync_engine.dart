/// محرك المزامنة.
///
/// التزامات هذا الملف:
///   * نسخة واحدة فقط تعمل في الوقت نفسه (قفل مبني على `Future`).
///   * ترتيب الـ Outbox صادر عن `created_at_ms` (FIFO).
///   * كل تعديل يُطبَّق محليًا أولًا، فلا تنتظر الشاشة الشبكة أبدًا.
///   * أخطاء الشبكة/5xx تُعاد بمؤخرة أسيّة؛ 23505 على التراجع يُعدّ نجاحًا؛
///     4xx يحول العملية إلى «بحاجة مراجعة» ولا تُكرَّر إلى الأبد.
///   * السحب يستخدم `server_received_at` كعلامة مائية، ويسحب نافذة تداخل
///     خمس دقايق للخلف.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/models/models.dart';
import '../remote/backend.dart';
import '../remote/remote_household.dart';
import 'outbox_builder.dart';
import '../../core/sync/sync_policy.dart';
import '../../core/ids/uuid_v7.dart';
import '../../core/ledger/ledger_math.dart';
import '../../core/sync/reconciliation.dart';
import '../../core/time/billing_clock.dart';
import '../../core/time/clock.dart';

enum SyncPhase { idle, syncing, offline, review, error }

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.idle,
    this.pending = 0,
    this.review = 0,
    this.lastSyncAt,
    this.message,
  });

  final SyncPhase phase;
  final int pending;
  final int review;
  final DateTime? lastSyncAt;
  final String? message;

  bool get isSyncing => phase == SyncPhase.syncing;
  bool get isOffline => phase == SyncPhase.offline;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pending,
    int? review,
    DateTime? lastSyncAt,
    String? message,
  }) {
    return SyncStatus(
      phase: phase ?? this.phase,
      pending: pending ?? this.pending,
      review: review ?? this.review,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      message: message ?? this.message,
    );
  }
}

class SyncEngine extends ChangeNotifier {
  SyncEngine({
    required this.store,
    required this.backend,
    required this.remote,
    this.clockSkewThresholdMinutes = 5,
  });

  final LocalStore store;
  final Backend backend;
  final RemoteHousehold remote;

  String? householdId;
  ClockSample? lastClockSample;
  SyncStatus status = const SyncStatus();
  Future<void>? _running;

  void attachHousehold(String? id) {
    if (householdId == id) return;
    householdId = id;
    if (id == null) {
      status = const SyncStatus();
    }
  }

  int get pendingCount => status.pending;

  /// يبدأ مزامنة واحدة إن لم تعمل أخرى.
  Future<void> syncNow() {
    final current = _running;
    if (current != null) return current;
    final future = _runSync();
    _running = future;
    return future.whenComplete(() {
      _running = null;
    });
  }

  Future<void> _runSync() async {
    final hh = householdId;
    if (hh == null) return;
    _set(SyncStatus(phase: SyncPhase.syncing));
    try {
      final clock = await _checkClock();
      await pushPending();
      await pullChanges();
      await reconcileChecksums();
      await confirmExpiredUndos();
      final pending = await store.countOutbox();
      final review = await store.countReview();
      _set(
        status.copyWith(
          phase: review > 0 ? SyncPhase.review : SyncPhase.idle,
          pending: pending,
          review: review,
          lastSyncAt: DateTime.now(),
          message: clock?.skewed == true ? 'clock_skew' : null,
        ),
      );
    } on Object catch (error) {
      final message = error.toString();
      final offline = message.contains('SocketException') ||
          message.contains('timeout') ||
          message.contains('unreachable') ||
          message.contains('Network is disconnected') ||
          message.contains('No address associated');
      _set(
        status.copyWith(
          phase: offline ? SyncPhase.offline : SyncPhase.error,
          message: offline ? 'offline' : 'sync_failed',
        ),
      );
    }
  }

  /// يقارن ساعة الجهاز بـ `server_time()`.
  Future<ClockSample?> _checkClock() async {
    try {
      final response = await remote.serverTime();
      final serverMs = asInt(response['server_time_ms']);
      if (serverMs == 0) return null;
      final deviceMs = DateTime.now().millisecondsSinceEpoch;
      final sample = compareClocks(serverUtcMs: serverMs, deviceUtcMs: deviceMs);
      lastClockSample = sample;
      return sample;
    } on Object {
      return lastClockSample;
    }
  }

  Future<void> pushPending() async {
    final hh = householdId;
    if (hh == null) return;
    var guard = 0;
    while (guard++ < 200) {
      final item = await store.nextOutboxItem();
      if (item == null) break;
      Map<String, Object?> payload;
      try {
        payload = Map<String, Object?>.from(jsonDecode(item.payload) as Map);
      } on Object {
        await store.markOutboxReview(item.id, 'invalid_payload');
        continue;
      }
      try {
        final result = await remote.pushOperation(item.op, payload);
        if (result['ok'] == true) {
          await store.markOutboxSent(item.id);
          if (result['duplicate'] == true) {
            // ترجيع سبق تطبيقه — يُعدّ نجاحًا ولا يُكرَّر.
            continue;
          }
          continue;
        }
        if (result['conflict'] == true) {
          await store.markOutboxReview(item.id, 'conflict');
          continue;
        }
        await store.markOutboxReview(item.id, result['error']?.toString() ?? 'rejected');
      } on Object catch (error) {
        final message = error.toString();
        final sqlState = _sqlState(message);
        final outcome = classifySyncError(
          httpStatus: _httpStatus(message),
          sqlState: sqlState,
          message: message,
        );
        if (outcome == SyncOutcome.retry) {
          await store.markOutboxRetry(
            item.id,
            message,
            SyncBackoff.delayForAttempt((item.attempts == 0 ? 1 : item.attempts) + 1),
          );
          return;
        }
        await store.markOutboxReview(item.id, message);
      }
    }
  }

  Future<void> pullChanges() async {
    final hh = householdId;
    if (hh == null) return;
    final rawCursor = await store.meta('sync.cursor');
    final cursor = rawCursor == null ? null : DateTime.tryParse(rawCursor);
    final response = await remote.syncPull(hh, cursor: cursor);
    final rows = (response['rows'] as List?) ?? const [];
    for (final row in rows) {
      await _applyRow(row);
    }
    final next = response['next_cursor'];
    if (next != null) {
      await store.setMeta('sync.cursor', next.toString());
    }
    await store.setMeta('sync.last_pull_at', DateTime.now().toIso8601String());
  }

  Future<void> _applyRow(Object? row) async {
    if (row is! Map) return;
    final map = Map<String, Object?>.from(row);
    final table = map['table'] as String?;
    final data = map['data'];
    if (data is! Map) return;
    final payload = Map<String, Object?>.from(data);
    switch (table) {
      case 'ledger':
        final entry = LedgerEntry.fromJson(payload);
        await store.upsertEntries([
          entry.copyWith(
            status: EntryStatus.synced,
            serverReceivedAtMs: payload['server_received_at_ms'] as int?,
          ),
        ]);
        break;
      case 'bills':
        await store.upsertBills([Bill.fromJson(payload)]);
        break;
      case 'templates':
        await store.upsertTemplates([BillTemplate.fromJson(payload)]);
        break;
      case 'categories':
        await store.upsertCategories([Category.fromJson(payload)]);
        break;
      case 'comments':
        await store.upsertComments([Comment.fromJson(payload)]);
        break;
      case 'notifications':
        await store.upsertNotifications([Notification.fromJson(payload)]);
        break;
      default:
        break;
    }
  }

  /// يقارن بصمة الشهرين الحاليين ويعيد السحب إن كان هناك اختلاف.
  Future<void> reconcileChecksums() async {
    final hh = householdId;
    if (hh == null) return;
    final now = DateTime.now();
    final current = monthWindowFor(now.millisecondsSinceEpoch);
    final windows = <MonthWindow>[current, current.previous];
    for (final window in windows) {
      final entries = await store.entries(hh);
      final localEntries = entries
          .where((e) => e.occurredAtMs >= window.startUtcMs && e.occurredAtMs < window.endUtcMs)
          .toList();
      final localChecksum = ledgerChecksum(localEntries);
      final serverChecksum = await remote.ledgerChecksum(
        householdId: hh,
        start: DateTime.fromMillisecondsSinceEpoch(window.startUtcMs, isUtc: true),
        end: DateTime.fromMillisecondsSinceEpoch(window.endUtcMs, isUtc: true),
      );
      if (serverChecksum.isEmpty) continue;
      if (localChecksum != serverChecksum) {
        // اختلاف: أعد السحب لنافذة الشهر بالكامل.
        await remote.syncPull(
          hh,
          cursor: DateTime.fromMillisecondsSinceEpoch(window.startUtcMs - 300000, isUtc: true),
          limit: 500,
        );
      }
    }
  }

  /// يحوّل العمليات المحتجزة في نافذة العشر ثوانٍ إلى إرسال بعد انتهائها.
  Future<void> confirmExpiredUndos() async {
    final expired = await store.expiredUndos();
    for (final undo in expired) {
      final payload = Map<String, Object?>.from(
        jsonDecode(undo.payload) as Map,
      );
      await store.enqueueOutbox([
        OutboxItem(
          id: UuidV7.next(),
          op: payload['op'] as String? ?? OutboxOp.entryUpsert,
          payload: jsonEncode(payload),
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      ]);
      await store.deletePendingUndo(undo.id);
    }
  }

  int _sqlState(String message) {
    final match = RegExp(r"'([0-9A-Z]{5})'").firstMatch(message);
    return match == null ? 0 : int.tryParse(match.group(1)!) ?? 0;
  }

  int _httpStatus(String message) {
    final match = RegExp(r'(\d{3})\s').firstMatch(message);
    return match == null ? 0 : int.tryParse(match.group(1)!) ?? 0;
  }

  void _set(SyncStatus next) {
    status = next;
    notifyListeners();
  }
}

/// ينسخ عملية إلى الإرسال بعد أن ينتهي ظهور لافتة «تراجع».
Future<void> commitPendingUndo(
  LocalStore store,
  Map<String, Object?> payload,
) async {
  await store.enqueueOutbox([
    OutboxItem(
      id: UuidV7.next(),
      op: payload['op'] as String? ?? OutboxOp.entryUpsert,
      payload: jsonEncode(payload),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    ),
  ]);
}

/// يبني مدخل الدفتر مع حماية من تواريخ المستقبل البعيدة.
Future<LedgerEntry> buildEntryGuarded(LedgerEntry entry) async {
  if (!isTooFarInFuture(entry.occurredAtMs)) return entry;
  return entry.copyWith(occurredAtMs: DateTime.now().millisecondsSinceEpoch);
}
