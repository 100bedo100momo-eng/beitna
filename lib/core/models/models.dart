/// Immutable domain models shared by the local database, the sync engine and
/// the UI.
///
/// Every class is JSON-serialisable because the same payload is written to the
/// local `outbox` table and replayed against Supabase. Field names are snake
/// case on purpose: they match the SQL columns one to one, which keeps the
/// mapping auditable.
library;

import '../money.dart';
import '../ledger/split_math.dart';

/// How a ledger row affects the household balance.
enum EntryType {
  /// Money entering the house treasury.
  deposit,

  /// Money leaving the treasury (paid from the house).
  expense,

  /// Transfer from the treasury into a savings goal.
  goalDeposit,

  /// Transfer from a goal back into the treasury.
  goalWithdrawal,

  /// Reimbursement of a member who paid from their own pocket.
  settlement,

  /// The opposite of an existing row; always carries a negative amount.
  reversal,
}

/// Who actually paid for an expense.
enum PaymentSource {
  /// The household treasury was debited.
  house,

  /// One member paid from their own pocket; the treasury owes them.
  pocket,
}

enum EntryStatus { pending, synced, needsReview }

/// A single append-only ledger row.
///
/// The ledger is never edited or deleted. Corrections add a [EntryType.reversal]
/// row plus a replacement row that points at the original through
/// [replacesEntryId].
class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.householdId,
    required this.userId,
    required this.type,
    required this.amountMinor,
    required this.occurredAtMs,
    required this.createdAtDeviceMs,
    required this.tzOffsetMinutes,
    this.categoryId,
    this.note,
    this.paymentSource = PaymentSource.house,
    this.serverReceivedAtMs,
    this.reversalOf,
    this.replacesEntryId,
    this.billId,
    this.goalId,
    this.settlesForUserId,
    this.exceptional = false,
    this.important = false,
    this.clockSkew = false,
    this.status = EntryStatus.pending,
    this.attachmentPath,
    this.imageHash,
    this.splits = const [],
  });

  final String id;
  final String householdId;
  final String userId;
  final EntryType type;

  /// Positive for money in, negative for a reversal.
  final int amountMinor;
  final String? categoryId;
  final String? note;
  final PaymentSource paymentSource;
  final int occurredAtMs;

  /// Device wall clock at creation (epoch millis), used for diagnostics.
  final int createdAtDeviceMs;

  /// Device UTC offset in minutes at creation (e.g. 180 for Cairo in summer).
  final int tzOffsetMinutes;

  /// Server stamp; `null` while the row is still in the outbox.
  final int? serverReceivedAtMs;

  /// Id of the row this row reverses (only for [EntryType.reversal]).
  final String? reversalOf;

  /// Id of the row this row replaces (only for corrections).
  final String? replacesEntryId;

  final String? billId;
  final String? goalId;

  /// For settlements: the member being reimbursed.
  final String? settlesForUserId;

  final bool exceptional;
  final bool important;
  final bool clockSkew;
  final EntryStatus status;

  /// Local path of the receipt image (never uploaded automatically).
  final String? attachmentPath;
  final String? imageHash;

  /// Category lines for split expenses. Empty for single-category rows.
  final List<Split> splits;

  bool get isReversal => type == EntryType.reversal;

  bool get isHousePaid =>
      type == EntryType.expense && paymentSource == PaymentSource.house;

  bool get isPocketPaid =>
      type == EntryType.expense && paymentSource == PaymentSource.pocket;

  /// Category lines that actually count for reports.
  List<Split> get effectiveSplits {
    if (splits.isNotEmpty) return splits;
    if (categoryId != null && categoryId!.isNotEmpty) {
      return [Split(categoryId: categoryId!, amountMinor: amountMinor.abs())];
    }
    return const [];
  }

  bool get hasAttachment => attachmentPath != null && attachmentPath!.isNotEmpty;

  /// Absolute value; used for totals and display.
  int get magnitude => amountMinor.abs();

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'user_id': userId,
        'type': type.wire,
        'amount_minor': amountMinor,
        'category_id': categoryId,
        'note': note,
        'payment_source': paymentSource.name,
        'occurred_at_ms': occurredAtMs,
        'created_at_device_ms': createdAtDeviceMs,
        'tz_offset_minutes': tzOffsetMinutes,
        'server_received_at_ms': serverReceivedAtMs,
        'reversal_of': reversalOf,
        'replaces_entry_id': replacesEntryId,
        'bill_id': billId,
        'goal_id': goalId,
        'settles_for_user_id': settlesForUserId,
        'exceptional': exceptional,
        'important': important,
        'clock_skew': clockSkew,
        'status': status.name,
        'attachment_path': attachmentPath,
        'image_hash': imageHash,
        'splits': [for (final s in splits) s.toJson()],
      };

  factory LedgerEntry.fromJson(Map<String, Object?> json) {
    return LedgerEntry(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      type: _entryType(json['type']),
      amountMinor: (json['amount_minor'] as num?)?.toInt() ?? 0,
      categoryId: json['category_id'] as String?,
      note: json['note'] as String?,
      paymentSource: _paymentSource(json['payment_source']),
      occurredAtMs: (json['occurred_at_ms'] as num?)?.toInt() ?? 0,
      createdAtDeviceMs: (json['created_at_device_ms'] as num?)?.toInt() ?? 0,
      tzOffsetMinutes: (json['tz_offset_minutes'] as num?)?.toInt() ?? 120,
      serverReceivedAtMs: (json['server_received_at_ms'] as num?)?.toInt(),
      reversalOf: json['reversal_of'] as String?,
      replacesEntryId: json['replaces_entry_id'] as String?,
      billId: json['bill_id'] as String?,
      goalId: json['goal_id'] as String?,
      settlesForUserId: json['settles_for_user_id'] as String?,
      exceptional: json['exceptional'] as bool? ?? false,
      important: json['important'] as bool? ?? false,
      clockSkew: json['clock_skew'] as bool? ?? false,
      status: _entryStatus(json['status']),
      attachmentPath: json['attachment_path'] as String?,
      imageHash: json['image_hash'] as String?,
      splits: [
        for (final raw in (json['splits'] as List?) ?? const [])
          if (raw is Map) Split.fromJson(Map<String, Object?>.from(raw)),
      ],
    );
  }

  LedgerEntry copyWith({
    EntryType? type,
    int? amountMinor,
    String? categoryId,
    String? note,
    PaymentSource? paymentSource,
    int? occurredAtMs,
    int? serverReceivedAtMs,
    String? reversalOf,
    String? replacesEntryId,
    String? billId,
    String? goalId,
    String? settlesForUserId,
    bool? exceptional,
    bool? important,
    bool? clockSkew,
    EntryStatus? status,
    String? attachmentPath,
    List<Split>? splits,
  }) {
    return LedgerEntry(
      id: id,
      householdId: householdId,
      userId: userId,
      type: type ?? this.type,
      amountMinor: amountMinor ?? this.amountMinor,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      paymentSource: paymentSource ?? this.paymentSource,
      occurredAtMs: occurredAtMs ?? this.occurredAtMs,
      createdAtDeviceMs: createdAtDeviceMs,
      tzOffsetMinutes: tzOffsetMinutes,
      serverReceivedAtMs: serverReceivedAtMs ?? this.serverReceivedAtMs,
      reversalOf: reversalOf ?? this.reversalOf,
      replacesEntryId: replacesEntryId ?? this.replacesEntryId,
      billId: billId ?? this.billId,
      goalId: goalId ?? this.goalId,
      settlesForUserId: settlesForUserId ?? this.settlesForUserId,
      exceptional: exceptional ?? this.exceptional,
      important: important ?? this.important,
      clockSkew: clockSkew ?? this.clockSkew,
      status: status ?? this.status,
      attachmentPath: attachmentPath ?? this.attachmentPath,
      imageHash: imageHash,
      splits: splits ?? this.splits,
    );
  }
}

/// Snake-case name used by the database check constraint, the sync payloads
/// and the golden fixture.
extension EntryTypeWire on EntryType {
  String get wire => switch (this) {
        EntryType.deposit => 'deposit',
        EntryType.expense => 'expense',
        EntryType.goalDeposit => 'goal_deposit',
        EntryType.goalWithdrawal => 'goal_withdrawal',
        EntryType.settlement => 'settlement',
        EntryType.reversal => 'reversal',
      };
}

/// Accepts the wire name (`goal_deposit`) and the Dart name (`goalDeposit`).
/// An unknown value throws: silently treating it as an expense would move
/// money in the wrong direction.
EntryType entryTypeFromWire(Object? value) {
  if (value is EntryType) return value;
  for (final type in EntryType.values) {
    if (type.wire == value || type.name == value) return type;
  }
  throw FormatException('Unknown ledger entry type: $value');
}

EntryType _entryType(Object? value) => entryTypeFromWire(value);

EntryStatus _entryStatus(Object? value) {
  if (value is EntryStatus) return value;
  return EntryStatus.values.firstWhere(
    (status) => status.name == value,
    orElse: () => EntryStatus.pending,
  );
}

PaymentSource _paymentSource(Object? value) {
  if (value is PaymentSource) return value;
  return value == 'pocket' ? PaymentSource.pocket : PaymentSource.house;
}

/// Lifecycle of a recurring bill instance.
enum BillStatus { pending, paid, duplicate, cancelled }

/// One concrete bill for one month, derived from a [BillTemplate].
class Bill {
  const Bill({
    required this.id,
    required this.householdId,
    required this.templateId,
    required this.period,
    required this.amountMinor,
    required this.dueDay,
    required this.dueAtMs,
    required this.status,
    required this.createdAtMs,
    this.paidEntryId,
    this.duplicateFlag = false,
    this.duplicateOf,
    this.version = 1,
  });

  final String id;
  final String householdId;
  final String templateId;
  final String period; // YYYY-MM in Cairo time
  final int amountMinor;
  final int dueDay;
  final int dueAtMs;
  final BillStatus status;
  final int createdAtMs;
  final String? paidEntryId;
  final bool duplicateFlag;
  final String? duplicateOf;
  final int version;

  Bill copyWith({
    BillStatus? status,
    String? paidEntryId,
    bool? duplicateFlag,
    String? duplicateOf,
    int? version,
  }) {
    return Bill(
      id: id,
      householdId: householdId,
      templateId: templateId,
      period: period,
      amountMinor: amountMinor,
      dueDay: dueDay,
      dueAtMs: dueAtMs,
      status: status ?? this.status,
      createdAtMs: createdAtMs,
      paidEntryId: paidEntryId ?? this.paidEntryId,
      duplicateFlag: duplicateFlag ?? this.duplicateFlag,
      duplicateOf: duplicateOf ?? this.duplicateOf,
      version: version ?? this.version,
    );
  }

  bool get isPending => status == BillStatus.pending;
  bool get isLate => status == BillStatus.pending && dueAtMs < DateTime.now().millisecondsSinceEpoch;

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'template_id': templateId,
        'period': period,
        'amount_minor': amountMinor,
        'due_day': dueDay,
        'due_at_ms': dueAtMs,
        'status': status.name,
        'paid_entry_id': paidEntryId,
        'duplicate_flag': duplicateFlag,
        'duplicate_of': duplicateOf,
        'version': version,
        'created_at_ms': createdAtMs,
      };

  factory Bill.fromJson(Map<String, Object?> json) {
    return Bill(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      templateId: json['template_id'] as String? ?? '',
      period: json['period'] as String? ?? '',
      amountMinor: (json['amount_minor'] as num?)?.toInt() ?? 0,
      dueDay: (json['due_day'] as num?)?.toInt() ?? 1,
      dueAtMs: (json['due_at_ms'] as num?)?.toInt() ?? 0,
      status: BillStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => BillStatus.pending,
      ),
      createdAtMs: (json['created_at_ms'] as num?)?.toInt() ?? 0,
      paidEntryId: json['paid_entry_id'] as String?,
      duplicateFlag: json['duplicate_flag'] as bool? ?? false,
      duplicateOf: json['duplicate_of'] as String?,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}

/// A reusable recurring bill definition.
enum BillDueMode { dayOfMonth, lastDayOfMonth }

/// How the estimate is derived.
enum EstimateMode { fixed, average3 }

class BillTemplate {
  const BillTemplate({
    required this.id,
    required this.householdId,
    required this.name,
    required this.iconKey,
    required this.categoryId,
    required this.dueMode,
    required this.dueDay,
    required this.remindDaysBefore,
    required this.estimateMode,
    this.estimateMinor,
    this.defaultSource = PaymentSource.house,
    this.version = 1,
    this.archived = false,
    this.updatedAtMs = 0,
  });

  BillTemplate copyWith({
    String? name,
    String? categoryId,
    BillDueMode? dueMode,
    int? dueDay,
    int? remindDaysBefore,
    EstimateMode? estimateMode,
    int? estimateMinor,
    PaymentSource? defaultSource,
    bool? archived,
    int? version,
    int? updatedAtMs,
  }) {
    return BillTemplate(
      id: id,
      householdId: householdId,
      name: name ?? this.name,
      iconKey: iconKey,
      categoryId: categoryId ?? this.categoryId,
      dueMode: dueMode ?? this.dueMode,
      dueDay: dueDay ?? this.dueDay,
      remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
      estimateMode: estimateMode ?? this.estimateMode,
      estimateMinor: estimateMinor ?? this.estimateMinor,
      defaultSource: defaultSource ?? this.defaultSource,
      version: version ?? this.version,
      archived: archived ?? this.archived,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  final String id;
  final String householdId;
  final String name;
  final String iconKey;
  final String? categoryId;
  final BillDueMode dueMode;
  final int dueDay;
  final int remindDaysBefore;
  final EstimateMode estimateMode;
  final int? estimateMinor;
  final PaymentSource defaultSource;
  final int version;
  final bool archived;
  final int updatedAtMs;

  /// Estimated amount: fixed value, or the average of the last three paid
  /// instances (computed by the caller, which owns the history).
  int resolvedEstimate(int fallbackAverageMinor) {
    if (estimateMode == EstimateMode.fixed && estimateMinor != null) {
      return estimateMinor!;
    }
    return fallbackAverageMinor;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'name': name,
        'icon_key': iconKey,
        'category_id': categoryId,
        'due_mode': dueMode.name,
        'due_day': dueDay,
        'remind_days_before': remindDaysBefore,
        'estimate_mode': estimateMode.name,
        'estimate_minor': estimateMinor,
        'default_source': defaultSource.name,
        'version': version,
        'archived': archived,
        'updated_at_ms': updatedAtMs,
      };

  factory BillTemplate.fromJson(Map<String, Object?> json) {
    return BillTemplate(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      iconKey: json['icon_key'] as String? ?? 'doc',
      categoryId: json['category_id'] as String?,
      dueMode: BillDueMode.values.firstWhere(
        (m) => m.name == json['due_mode'],
        orElse: () => BillDueMode.dayOfMonth,
      ),
      dueDay: (json['due_day'] as num?)?.toInt() ?? 1,
      remindDaysBefore: (json['remind_days_before'] as num?)?.toInt() ?? 3,
      estimateMode: EstimateMode.values.firstWhere(
        (m) => m.name == json['estimate_mode'],
        orElse: () => EstimateMode.average3,
      ),
      estimateMinor: (json['estimate_minor'] as num?)?.toInt(),
      defaultSource: json['default_source'] == 'pocket'
          ? PaymentSource.pocket
          : PaymentSource.house,
      version: (json['version'] as num?)?.toInt() ?? 1,
      archived: json['archived'] as bool? ?? false,
      updatedAtMs: (json['updated_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A category (كهربا، مية، إيجار …).
enum CategoryKind { expense, income, mixed }

class Category {
  const Category({
    required this.id,
    required this.householdId,
    required this.name,
    required this.iconKey,
    this.colorKey = 'terracotta',
    this.kind = CategoryKind.expense,
    this.archived = false,
  });

  final String id;
  final String householdId;
  final String name;
  final String iconKey;
  final String colorKey;
  final CategoryKind kind;
  final bool archived;

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'name': name,
        'icon_key': iconKey,
        'color_key': colorKey,
        'kind': kind.name,
        'archived': archived,
      };

  Category copyWith({String? name, String? iconKey, String? colorKey, bool? archived}) {
    return Category(
      id: id,
      householdId: householdId,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorKey: colorKey ?? this.colorKey,
      kind: kind,
      archived: archived ?? this.archived,
    );
  }

  factory Category.fromJson(Map<String, Object?> json) {
    return Category(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      iconKey: json['icon_key'] as String? ?? 'dot',
      colorKey: json['color_key'] as String? ?? 'terracotta',
      kind: CategoryKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => CategoryKind.expense,
      ),
      archived: json['archived'] as bool? ?? false,
    );
  }
}

/// A shared savings goal (جهاز، رحلة، طوارئ).
class Goal {
  const Goal({
    required this.id,
    required this.householdId,
    required this.name,
    required this.targetMinor,
    required this.currentMinor,
    this.version = 1,
    this.archived = false,
    this.iconKey = 'jar',
  });

  final String id;
  final String householdId;
  final String name;
  final int targetMinor;
  final int currentMinor;
  final int version;
  final bool archived;
  final String iconKey;

  double get progress {
    if (targetMinor <= 0) return 0;
    return (currentMinor / targetMinor).clamp(0.0, 1.0).toDouble();
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'name': name,
        'target_minor': targetMinor,
        'current_minor': currentMinor,
        'version': version,
        'archived': archived,
        'icon_key': iconKey,
      };

  factory Goal.fromJson(Map<String, Object?> json) {
    return Goal(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      targetMinor: (json['target_minor'] as num?)?.toInt() ?? 0,
      currentMinor: (json['current_minor'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 1,
      archived: json['archived'] as bool? ?? false,
      iconKey: json['icon_key'] as String? ?? 'jar',
    );
  }
}

/// A monthly cap, either for one category or for the whole household.
class Budget {
  const Budget({
    required this.householdId,
    required this.scope,
    required this.limitMinor,
    required this.version,
    this.categoryId,
    this.updatedAtMs = 0,
  });

  final String householdId;
  final String scope; // 'category' | 'total'
  final String? categoryId;
  final int limitMinor;
  final int version;
  final int updatedAtMs;

  Map<String, Object?> toJson() => {
        'household_id': householdId,
        'scope': scope,
        'category_id': categoryId,
        'limit_minor': limitMinor,
        'version': version,
        'updated_at_ms': updatedAtMs,
      };

  factory Budget.fromJson(Map<String, Object?> json) {
    return Budget(
      householdId: json['household_id'] as String? ?? '',
      scope: json['scope'] as String? ?? 'total',
      categoryId: json['category_id'] as String?,
      limitMinor: (json['limit_minor'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 1,
      updatedAtMs: (json['updated_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A threaded remark on any ledger row.
class Comment {
  const Comment({
    required this.id,
    required this.entryId,
    required this.authorId,
    required this.body,
    required this.createdAtMs,
    this.serverReceivedAtMs,
  });

  final String id;
  final String entryId;
  final String authorId;
  final String body;
  final int createdAtMs;
  final int? serverReceivedAtMs;

  Map<String, Object?> toJson() => {
        'id': id,
        'entry_id': entryId,
        'author_id': authorId,
        'body': body,
        'created_at_ms': createdAtMs,
        'server_received_at_ms': serverReceivedAtMs,
      };

  factory Comment.fromJson(Map<String, Object?> json) {
    return Comment(
      id: json['id'] as String,
      entryId: json['entry_id'] as String? ?? '',
      authorId: json['author_id'] as String? ?? '',
      body: json['body'] as String? ?? '',
      createdAtMs: (json['created_at_ms'] as num?)?.toInt() ?? 0,
      serverReceivedAtMs: (json['server_received_at_ms'] as num?)?.toInt(),
    );
  }
}

enum NotificationKind { ledgerActivity, billDue, budgetAlert, system }

/// A notification row. Local notifications are scheduled from it; push
/// notifications are sent by the Edge Function from the same row.
class Notification {
  const Notification({
    required this.id,
    required this.householdId,
    required this.recipientId,
    required this.kind,
    required this.title,
    required this.body,
    this.entryId,
    this.createdAtMs = 0,
    this.readAtMs,
    this.firedAtMs,
    this.deliveredAtMs,
    this.silent = false,
    this.scheduledForMs = 0,
  });

  final String id;
  final String householdId;
  final String recipientId;
  final NotificationKind kind;
  final String title;
  final String body;
  final String? entryId;
  final int createdAtMs;
  final int? readAtMs;
  final int? firedAtMs;
  final int? deliveredAtMs;
  final bool silent;
  /// Epoch ms at which a local notification should fire (bill reminders).
  final int scheduledForMs;

  bool get isRead => readAtMs != null;

  Notification copyWithRead() => Notification(
        id: id,
        householdId: householdId,
        recipientId: recipientId,
        kind: kind,
        title: title,
        body: body,
        entryId: entryId,
        createdAtMs: createdAtMs,
        readAtMs: createdAtMs,
        firedAtMs: firedAtMs,
        deliveredAtMs: deliveredAtMs,
        silent: silent,
        scheduledForMs: scheduledForMs,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'recipient_id': recipientId,
        'kind': kind.name,
        'title': title,
        'body': body,
        'entry_id': entryId,
        'created_at_ms': createdAtMs,
        'read_at_ms': readAtMs,
        'fired_at_ms': firedAtMs,
        'delivered_at_ms': deliveredAtMs,
        'silent': silent,
        'scheduled_for_ms': scheduledForMs,
      };

  factory Notification.fromJson(Map<String, Object?> json) {
    return Notification(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      recipientId: json['recipient_id'] as String? ?? '',
      kind: NotificationKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => NotificationKind.system,
      ),
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      entryId: json['entry_id'] as String?,
      createdAtMs: (json['created_at_ms'] as num?)?.toInt() ?? 0,
      readAtMs: (json['read_at_ms'] as num?)?.toInt(),
      firedAtMs: (json['fired_at_ms'] as num?)?.toInt(),
      deliveredAtMs: (json['delivered_at_ms'] as num?)?.toInt(),
      silent: json['silent'] as bool? ?? false,
      scheduledForMs: (json['scheduled_for_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One queued write. The payload is the JSON of the operation; the sync
/// engine replays it verbatim until the server accepts it.
class OutboxItem {
  const OutboxItem({
    required this.id,
    required this.op,
    required this.payload,
    required this.createdAtMs,
    this.attempts = 0,
    this.nextAttemptAtMs = 0,
    this.state = 'pending',
    this.lastError,
  });

  final String id;
  final String op;
  final String payload;
  final int createdAtMs;
  final int attempts;
  final int nextAttemptAtMs;
  final String state;
  final String? lastError;

  bool get isPending => state == 'pending';
  bool get isInflight => state == 'inflight';
  bool get isBlocked => state == 'needs_review';

  Map<String, Object?> toJson() => {
        'id': id,
        'op': op,
        'payload': payload,
        'created_at_ms': createdAtMs,
        'attempts': attempts,
        'next_attempt_at_ms': nextAttemptAtMs,
        'state': state,
        'last_error': lastError,
      };
}

/// A pairing code, stored locally so an offline household can still be listed
/// (the server remains the authority).
class PairingCode {
  const PairingCode({
    required this.householdId,
    required this.codeHash,
    required this.expiresAtMs,
    required this.createdAtMs,
    this.usedAtMs,
    this.attempts = 0,
    this.lockedUntilMs,
    this.version = 1,
  });

  final String householdId;
  final String codeHash;
  final int expiresAtMs;
  final int createdAtMs;
  final int? usedAtMs;
  final int attempts;
  final int? lockedUntilMs;
  final int version;

  bool get isActive => usedAtMs == null && DateTime.now().millisecondsSinceEpoch < expiresAtMs;
  bool get isLocked => lockedUntilMs != null && DateTime.now().millisecondsSinceEpoch < lockedUntilMs!;
}

/// A locally held operation waiting for the ten-second undo window.
class PendingUndo {
  const PendingUndo({
    required this.id,
    required this.entryId,
    required this.payload,
    required this.createdAtMs,
    required this.expiresAtMs,
  });

  final String id;
  final String entryId;
  final String payload;
  final int createdAtMs;
  final int expiresAtMs;

  bool get expired => DateTime.now().millisecondsSinceEpoch >= expiresAtMs;
}

/// A household as cached locally.
class Household {
  const Household({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.createdAtMs,
    this.memberCount = 1,
  });

  final String id;
  final String name;
  final String ownerId;
  final int createdAtMs;
  final int memberCount;
}

/// A device registered for push notifications.
class DeviceRecord {
  const DeviceRecord({
    required this.id,
    required this.householdId,
    required this.userId,
    required this.platform,
    this.fcmToken,
    this.lastSeenMs = 0,
    this.revokedAtMs,
  });

  final String id;
  final String householdId;
  final String userId;
  final String platform;
  final String? fcmToken;
  final int lastSeenMs;
  final int? revokedAtMs;

  bool get canReceivePush => fcmToken != null && fcmToken!.isNotEmpty && revokedAtMs == null;

  Map<String, Object?> toJson() => {
        'id': id,
        'household_id': householdId,
        'user_id': userId,
        'platform': platform,
        'fcm_token': fcmToken,
        'last_seen_ms': lastSeenMs,
        'revoked_at_ms': revokedAtMs,
      };

  factory DeviceRecord.fromJson(Map<String, Object?> json) {
    return DeviceRecord(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      platform: json['platform'] as String? ?? 'android',
      fcmToken: json['fcm_token'] as String?,
      lastSeenMs: (json['last_seen_ms'] as num?)?.toInt() ?? 0,
      revokedAtMs: (json['revoked_at_ms'] as num?)?.toInt(),
    );
  }
}

/// The signed-in person's local profile (name, chosen character).
class AppUser {
  const AppUser({
    required this.userId,
    required this.email,
    required this.displayName,
    this.characterKey = 'member-a',
    this.updatedAtMs = 0,
  });

  final String userId;
  final String email;
  final String displayName;
  final String characterKey;
  final int updatedAtMs;

  Map<String, Object?> toJson() => {
        'user_id': userId,
        'email': email,
        'display_name': displayName,
        'character_key': characterKey,
        'updated_at_ms': updatedAtMs,
      };

  factory AppUser.fromJson(Map<String, Object?> json) {
    return AppUser(
      userId: json['user_id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      characterKey: json['character_key'] as String? ?? 'member-a',
      updatedAtMs: (json['updated_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A single key/value row of the `meta` table (settings, cursors, PIN hash).
class MetaRow {
  const MetaRow({required this.key, required this.value, required this.updatedAtMs});

  final String key;
  final String value;
  final int updatedAtMs;

  factory MetaRow.fromJson(Map<String, Object?> json) {
    return MetaRow(
      key: json['key'] as String? ?? '',
      value: json['value'] as String? ?? '',
      updatedAtMs: (json['updated_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

/// وضع الحساب لطرف واحد (يُحسب من الدفتر، لا يُخزَّن).
class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.label,
    required this.pocketSpent,
    required this.entitlement,
  });

  final String userId;
  final String label;
  final int pocketSpent;
  final int entitlement;
}

/// One suggested outlier: an expense above three times its category average.
class OutlierSuggestion {
  const OutlierSuggestion({
    required this.entryId,
    required this.categoryId,
    required this.categoryName,
    required this.amountMinor,
    required this.categoryAverageMinor,
    required this.ratio,
  });

  final String entryId;
  final String categoryId;
  final String categoryName;
  final int amountMinor;
  final int categoryAverageMinor;
  final double ratio;

  Money get amount => Money(amountMinor);
  Money get average => Money(categoryAverageMinor);
}
