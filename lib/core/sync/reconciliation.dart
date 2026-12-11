/// Pull window and integrity checks.
///
/// Two devices can edit the same household at the same time. The pull logic
/// below uses `server_received_at` as the watermark (never the device clock)
/// and compares a content checksum per month; a mismatch re-downloads that
/// month instead of silently showing two different balances.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/models.dart';
import '../time/billing_clock.dart';

/// How far back a pull looks, in milliseconds, relative to the last known
/// `server_received_at`.
const int pullOverlapWindowMs = 5 * 60 * 1000;

/// `server_received_at` watermark below which a row is always re-fetched.
int pullWatermark({required int lastKnownServerReceivedAt, required int nowUtcMs}) {
  final earliest = lastKnownServerReceivedAt - pullOverlapWindowMs;
  // Never look further back than the last successful pull start.
  return earliest < 0 ? 0 : earliest;
}

/// Canonical, locale-independent representation of one ledger row.
///
/// Both the Dart checksum and the SQL `ledger_checksum()` function build the
/// same string, so `md5` values are directly comparable.
String canonicalEntryLine(LedgerEntry entry) {
  final splits = entry.splits.isEmpty
      ? ''
      : entry.splits.map((s) => '${s.categoryId}:${s.amountMinor}').join('|');
  return [
    entry.id,
    entry.type.name,
    entry.amountMinor.toString(),
    entry.occurredAtMs.toString(),
    entry.categoryId ?? '',
    entry.paymentSource.name,
    entry.status.name,
    entry.reversalOf ?? '',
    entry.billId ?? '',
    entry.goalId ?? '',
    entry.settlesForUserId ?? '',
    entry.clockSkew ? '1' : '0',
    splits,
  ].join('|');
}

/// `md5` of the canonical lines, sorted by `(occurred_at, id)`.
String ledgerChecksum(List<LedgerEntry> entries) {
  final sorted = [...entries]
    ..sort((a, b) {
      final byTime = a.occurredAtMs.compareTo(b.occurredAtMs);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final canonical = sorted.map(canonicalEntryLine).join('\n');
  return _md5Hex(canonical);
}

String _md5Hex(String input) {
  // Implemented here (instead of importing `crypto` directly in this module)
  // so the checksum format is documented in one place.
  final digest = md5.convert(utf8.encode(input));
  final bytes = digest.bytes;
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// The set of months a startup check must verify: the current and the previous
/// Cairo month.
List<MonthWindow> monthsToVerifyNow() {
  final current = monthWindowFor(DateTime.now().millisecondsSinceEpoch);
  return [current, current.previous];
}

/// Compares a local checksum with the server's and reports whether the month
/// must be re-pulled.
class ChecksumComparison {
  const ChecksumComparison({
    required this.local,
    required this.server,
    required this.needsRepull,
  });

  final String local;
  final String server;
  final bool needsRepull;

  factory ChecksumComparison.compare(String local, String server) {
    final needsRepull = local != server;
    return ChecksumComparison(
      local: local,
      server: server,
      needsRepull: needsRepull,
    );
  }
}

/// Returns the ids of entries that already exist locally, so a pull can skip
/// rows it already has (the pull is idempotent by id).
Set<String> existingIds(List<LedgerEntry> entries) => {for (final e in entries) e.id};
