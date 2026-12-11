/// Typed repository layer over the local database.
///
/// Every write goes through here so the outbox bookkeeping and the "stream
/// refresh" hook cannot be forgotten by a feature.
library;

import 'dart:convert';

import '../../core/models/models.dart';
import 'app_database.dart';

class LocalStore {
  LocalStore(this.db);

  final AppDatabase db;

  // ---------------------------------------------------------------------------
  // Ledger
  // ---------------------------------------------------------------------------

  Stream<List<LedgerEntry>> watchEntries(String householdId) => db
      .watchQuery(
        'SELECT * FROM ledger WHERE household_id = ? '
        'ORDER BY occurred_at_ms ASC, id ASC',
        [householdId],
      )
      .map((rows) => rows.map(_entryFromRow).toList());

  Future<List<LedgerEntry>> entries(String householdId) async {
    final rows = db.query(
      'SELECT * FROM ledger WHERE household_id = ? '
      'ORDER BY occurred_at_ms ASC, id ASC',
      [householdId],
    );
    return rows.map(_entryFromRow).toList();
  }

  Future<LedgerEntry?> entryById(String id) async {
    final row = db._queryOne('SELECT * FROM ledger WHERE id = ?', [id]);
    return row == null ? null : _entryFromRow(row);
  }

  /// Inserts or replaces rows. The sync engine uses the same statement, which
  /// is what makes replaying a batch idempotent.
  Future<void> upsertEntries(List<LedgerEntry> entries) async {
    if (entries.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO ledger (id, household_id, user_id, type, amount_minor, category_id, '
        'note, payment_source, occurred_at_ms, created_at_device_ms, tz_offset_minutes, '
        'server_received_at_ms, reversal_of, replaces_entry_id, bill_id, goal_id, '
        'settles_for_user_id, exceptional, important, clock_skew, status, attachment_path, '
        'image_hash, splits) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) '
        'ON CONFLICT(id) DO UPDATE SET '
        'household_id=excluded.household_id, user_id=excluded.user_id, type=excluded.type, '
        'amount_minor=excluded.amount_minor, category_id=excluded.category_id, note=excluded.note, '
        'payment_source=excluded.payment_source, occurred_at_ms=excluded.occurred_at_ms, '
        'server_received_at_ms=excluded.server_received_at_ms, reversal_of=excluded.reversal_of, '
        'replaces_entry_id=excluded.replaces_entry_id, bill_id=excluded.bill_id, goal_id=excluded.goal_id, '
        'settles_for_user_id=excluded.settles_for_user_id, exceptional=excluded.exceptional, '
        'important=excluded.important, clock_skew=excluded.clock_skew, status=excluded.status, '
        'attachment_path=excluded.attachment_path, image_hash=excluded.image_hash, splits=excluded.splits',
      );
      try {
        for (final entry in entries) {
          statement.bind([
            entry.id,
            entry.householdId,
            entry.userId,
            entry.type.name,
            entry.amountMinor,
            entry.categoryId,
            entry.note,
            entry.paymentSource.name,
            entry.occurredAtMs,
            entry.createdAtDeviceMs,
            entry.tzOffsetMinutes,
            entry.serverReceivedAtMs,
            entry.reversalOf,
            entry.replacesEntryId,
            entry.billId,
            entry.goalId,
            entry.settlesForUserId,
            entry.exceptional ? 1 : 0,
            entry.important ? 1 : 0,
            entry.clockSkew ? 1 : 0,
            entry.status.name,
            entry.attachmentPath,
            entry.imageHash,
            jsonEncode([for (final s in entry.splits) s.toJson()]),
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  Future<void> updateEntryStatus(String id, EntryStatus status) async {
    db._exec('UPDATE ledger SET status = ? WHERE id = ?', [status.name, id]);
  }

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------

  Stream<List<Category>> watchCategories(String householdId) => db
      .watchQuery('SELECT * FROM categories WHERE household_id = ? ORDER BY name ASC', [householdId])
      .map((rows) => rows.map(_categoryFromRow).toList());

  Future<void> upsertCategories(List<Category> categories) async {
    if (categories.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO categories (id, household_id, name, icon_key, color_key, kind, archived) '
        'VALUES (?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, '
        'icon_key=excluded.icon_key, color_key=excluded.color_key, kind=excluded.kind, '
        'archived=excluded.archived',
      );
      try {
        for (final category in categories) {
          statement.bind([
            category.id,
            category.householdId,
            category.name,
            category.iconKey,
            category.colorKey,
            category.kind.name,
            category.archived ? 1 : 0,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Bills and templates
  // ---------------------------------------------------------------------------

  Future<List<Bill>> bills(String householdId) async {
    final rows = db.query(
      'SELECT * FROM bills WHERE household_id = ? ORDER BY due_at_ms ASC',
      [householdId],
    );
    return rows.map(_billFromRow).toList();
  }

  Stream<List<Bill>> watchBills(String householdId) => db
      .watchQuery('SELECT * FROM bills WHERE household_id = ? ORDER BY due_at_ms ASC', [householdId])
      .map((rows) => rows.map(_billFromRow).toList());

  Future<void> upsertBills(List<Bill> bills) async {
    if (bills.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO bills (id, household_id, template_id, period, amount_minor, due_day, due_at_ms, '
        'status, paid_entry_id, duplicate_flag, duplicate_of, version, created_at_ms) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
        'amount_minor=excluded.amount_minor, due_day=excluded.due_day, due_at_ms=excluded.due_at_ms, '
        'status=excluded.status, paid_entry_id=excluded.paid_entry_id, '
        'duplicate_flag=excluded.duplicate_flag, duplicate_of=excluded.duplicate_of, version=excluded.version',
      );
      try {
        for (final bill in bills) {
          statement.bind([
            bill.id,
            bill.householdId,
            bill.templateId,
            bill.period,
            bill.amountMinor,
            bill.dueDay,
            bill.dueAtMs,
            bill.status.name,
            bill.paidEntryId,
            bill.duplicateFlag ? 1 : 0,
            bill.duplicateOf,
            bill.version,
            bill.createdAtMs,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  Stream<List<BillTemplate>> watchTemplates(String householdId) => db
      .watchQuery('SELECT * FROM bill_templates WHERE household_id = ? ORDER BY name ASC', [householdId])
      .map((rows) => rows.map(_templateFromRow).toList());

  Future<void> upsertTemplates(List<BillTemplate> templates) async {
    if (templates.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO bill_templates (id, household_id, name, icon_key, category_id, due_mode, due_day, '
        'remind_days_before, estimate_mode, estimate_minor, default_source, version, archived, updated_at_ms) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
        'name=excluded.name, icon_key=excluded.icon_key, category_id=excluded.category_id, '
        'due_mode=excluded.due_mode, due_day=excluded.due_day, '
        'remind_days_before=excluded.remind_days_before, estimate_mode=excluded.estimate_mode, '
        'estimate_minor=excluded.estimate_minor, default_source=excluded.default_source, '
        'version=excluded.version, archived=excluded.archived, updated_at_ms=excluded.updated_at_ms',
      );
      try {
        for (final template in templates) {
          statement.bind([
            template.id,
            template.householdId,
            template.name,
            template.iconKey,
            template.categoryId,
            template.dueMode.name,
            template.dueDay,
            template.remindDaysBefore,
            template.estimateMode.name,
            template.estimateMinor,
            template.defaultSource.name,
            template.version,
            template.archived ? 1 : 0,
            template.updatedAtMs,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Budgets and goals
  // ---------------------------------------------------------------------------

  Stream<List<Budget>> watchBudgets(String householdId) => db
      .watchQuery('SELECT * FROM budgets WHERE household_id = ? ORDER BY scope ASC, category_id ASC', [householdId])
      .map((rows) => rows.map(_budgetFromRow).toList());

  Future<void> upsertBudgets(List<Budget> budgets) async {
    if (budgets.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO budgets (household_id, scope, category_id, limit_minor, version, updated_at_ms) '
        'VALUES (?,?,?,?,?,?) ON CONFLICT(household_id, scope, category_id) DO UPDATE SET '
        'limit_minor=excluded.limit_minor, version=excluded.version, updated_at_ms=excluded.updated_at_ms',
      );
      try {
        for (final budget in budgets) {
          statement.bind([
            budget.householdId,
            budget.scope,
            budget.categoryId,
            budget.limitMinor,
            budget.version,
            budget.updatedAtMs,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  Stream<List<Goal>> watchGoals(String householdId) => db
      .watchQuery('SELECT * FROM goals WHERE household_id = ? ORDER BY name ASC', [householdId])
      .map((rows) => rows.map(_goalFromRow).toList());

  Future<void> upsertGoals(List<Goal> goals) async {
    if (goals.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO goals (id, household_id, name, target_minor, current_minor, version, archived, icon_key) '
        'VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, '
        'target_minor=excluded.target_minor, current_minor=excluded.current_minor, '
        'version=excluded.version, archived=excluded.archived, icon_key=excluded.icon_key',
      );
      try {
        for (final goal in goals) {
          statement.bind([
            goal.id,
            goal.householdId,
            goal.name,
            goal.targetMinor,
            goal.currentMinor,
            goal.version,
            goal.archived ? 1 : 0,
            goal.iconKey,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Comments and notifications
  // ---------------------------------------------------------------------------

  Stream<List<Comment>> watchComments(String entryId) => db
      .watchQuery('SELECT * FROM comments WHERE entry_id = ? ORDER BY created_at_ms ASC', [entryId])
      .map((rows) => rows.map(_commentFromRow).toList());

  Future<void> upsertComments(List<Comment> comments) async {
    if (comments.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO comments (id, entry_id, author_id, body, created_at_ms, server_received_at_ms) '
        'VALUES (?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET body=excluded.body, '
        'server_received_at_ms=excluded.server_received_at_ms',
      );
      try {
        for (final comment in comments) {
          statement.bind([
            comment.id,
            comment.entryId,
            comment.authorId,
            comment.body,
            comment.createdAtMs,
            comment.serverReceivedAtMs,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  Future<List<Notification>> notifications(String recipientId) async {
    final rows = query(
      'SELECT * FROM notifications WHERE recipient_id = ? ORDER BY created_at_ms DESC',
      [recipientId],
    );
    return rows.map(_notificationFromRow).toList();
  }

  Stream<List<Notification>> watchNotifications(String recipientId) => db
      .watchQuery('SELECT * FROM notifications WHERE recipient_id = ? ORDER BY created_at_ms DESC', [recipientId])
      .map((rows) => rows.map(_notificationFromRow).toList());

  Future<void> upsertNotifications(List<Notification> notifications) async {
    if (notifications.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT INTO notifications (id, household_id, recipient_id, kind, title, body, entry_id, '
        'created_at_ms, read_at_ms, fired_at_ms, delivered_at_ms, silent, scheduled_for_ms) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
        'title=excluded.title, body=excluded.body, read_at_ms=excluded.read_at_ms, '
        'fired_at_ms=excluded.fired_at_ms, delivered_at_ms=excluded.delivered_at_ms, silent=excluded.silent, '
        'scheduled_for_ms=excluded.scheduled_for_ms',
      );
      try {
        for (final notification in notifications) {
          statement.bind([
            notification.id,
            notification.householdId,
            notification.recipientId,
            notification.kind.name,
            notification.title,
            notification.body,
            notification.entryId,
            notification.createdAtMs,
            notification.readAtMs,
            notification.firedAtMs,
            notification.deliveredAtMs,
            notification.silent ? 1 : 0,
            notification.scheduledForMs,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Outbox
  // ---------------------------------------------------------------------------

  Stream<List<OutboxItem>> watchOutbox() => db
      .watchQuery('SELECT * FROM outbox ORDER BY created_at_ms ASC, id ASC')
      .map((rows) => rows.map(_outboxFromRow).toList());

  Future<void> enqueueOutbox(List<OutboxItem> items) async {
    if (items.isEmpty) return;
    db.transaction(() {
      final statement = db.db.prepare(
        'INSERT OR REPLACE INTO outbox (id, op, payload, created_at_ms, attempts, next_attempt_at_ms, state, last_error) '
        'VALUES (?,?,?,?,?,?,?,?)',
      );
      try {
        for (final item in items) {
          statement.bind([
            item.id,
            item.op,
            item.payload,
            item.createdAtMs,
            item.attempts,
            item.nextAttemptAtMs,
            item.state,
            item.lastError,
          ]);
          statement.step();
        }
      } finally {
        statement.dispose();
      }
    });
  }

  Future<List<OutboxItem>> pendingOutbox({int limit = 500}) async {
    final rows = db.query(
      'SELECT * FROM outbox WHERE state = ? AND next_attempt_at_ms <= ? '
      'ORDER BY created_at_ms ASC, id ASC LIMIT ?',
      ['pending', DateTime.now().millisecondsSinceEpoch, limit],
    );
    return rows.map(_outboxFromRow).toList();
  }

  Future<OutboxItem?> nextOutboxItem() async {
    final rows = db.query(
      'SELECT * FROM outbox WHERE state = ? AND next_attempt_at_ms <= ? '
      'ORDER BY created_at_ms ASC, id ASC LIMIT 1',
      ['pending', DateTime.now().millisecondsSinceEpoch],
    );
    return rows.isEmpty ? null : _outboxFromRow(rows.first);
  }

  Future<void> markOutboxSent(String id) async {
    db._exec('UPDATE outbox SET state = ? WHERE id = ?', ['sent', id]);
  }

  Future<void> markOutboxRetry(String id, String error, Duration delay) async {
    final row = db._queryOne('SELECT attempts FROM outbox WHERE id = ?', [id]);
    final attempts = row == null ? 1 : ((row['attempts'] as int?) ?? 0) + 1;
    final next = DateTime.now().millisecondsSinceEpoch + delay.inMilliseconds;
    db._exec(
      'UPDATE outbox SET attempts = ?, next_attempt_at_ms = ?, state = ?, last_error = ? WHERE id = ?',
      [attempts, next, 'pending', error, id],
    );
  }

  Future<void> markOutboxReview(String id, String error) async {
    db._exec('UPDATE outbox SET state = ?, last_error = ? WHERE id = ?', ['needs_review', error, id]);
  }

  Future<void> requeueOutbox(String id) async {
    db._exec(
      "UPDATE outbox SET state = 'pending', next_attempt_at_ms = 0, attempts = 0 WHERE id = ?",
      [id],
    );
  }

  Future<void> deleteOutbox(String id) async {
    db._exec('DELETE FROM outbox WHERE id = ?', [id]);
  }

  Future<int> countOutbox() async {
    final row = db._queryOne('SELECT COUNT(*) AS count FROM outbox', const []);
    return (row?['count'] as int?) ?? 0;
  }

  Future<int> countReview() async {
    final row = db._queryOne(
      "SELECT COUNT(*) AS count FROM outbox WHERE state = 'needs_review'",
      const [],
    );
    return (row?['count'] as int?) ?? 0;
  }

  Future<int> countPending() async {
    final row = db._queryOne("SELECT COUNT(*) AS count FROM outbox WHERE state = 'pending'", const []);
    return (row?['count'] as int?) ?? 0;
  }

  // ---------------------------------------------------------------------------
  // Meta / sync state
  // ---------------------------------------------------------------------------

  Future<void> setMeta(String key, String value) async {
    db._exec(
      'INSERT INTO meta (key, value, updated_at_ms) VALUES (?,?,?) '
      'ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at_ms=excluded.updated_at_ms',
      [key, value, DateTime.now().millisecondsSinceEpoch],
    );
  }

  Future<String?> meta(String key) async {
    final row = db._queryOne('SELECT value FROM meta WHERE key = ?', [key]);
    return row?['value'] as String?;
  }

  Future<void> deleteMeta(String key) async {
    db._exec('DELETE FROM meta WHERE key = ?', [key]);
  }

  Stream<List<MetaRow>> watchMeta() => db
      .watchQuery('SELECT * FROM meta ORDER BY key ASC')
      .map((rows) => rows.map(_metaFromRow).toList());

  // ---------------------------------------------------------------------------
  // Pairing codes
  // ---------------------------------------------------------------------------

  Stream<List<PairingCode>> watchPairingCodes() => db
      .watchQuery('SELECT * FROM pairing_codes ORDER BY created_at_ms DESC')
      .map((rows) => rows.map(_pairingFromRow).toList());

  Future<void> upsertPairingCode(PairingCode code) async {
    db._exec(
      'INSERT INTO pairing_codes (household_id, code_hash, expires_at_ms, created_at_ms, used_at_ms, '
      'attempts, locked_until_ms, version) VALUES (?,?,?,?,?,?,?,?) '
      'ON CONFLICT(household_id) DO UPDATE SET code_hash=excluded.code_hash, '
      'expires_at_ms=excluded.expires_at_ms, created_at_ms=excluded.created_at_ms, '
      'used_at_ms=excluded.used_at_ms, attempts=excluded.attempts, '
      'locked_until_ms=excluded.locked_until_ms, version=excluded.version',
      [
        code.householdId,
        code.codeHash,
        code.expiresAtMs,
        code.createdAtMs,
        code.usedAtMs,
        code.attempts,
        code.lockedUntilMs,
        code.version,
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Pending undo (ten-second window)
  // ---------------------------------------------------------------------------

  Stream<List<PendingUndo>> watchPendingUndo() => db
      .watchQuery('SELECT * FROM pending_undo ORDER BY created_at_ms ASC')
      .map((rows) => rows.map(_pendingUndoFromRow).toList());

  Future<void> upsertPendingUndo(PendingUndo undo) async {
    db._exec(
      'INSERT OR REPLACE INTO pending_undo (id, entry_id, payload, created_at_ms, expires_at_ms) '
      'VALUES (?,?,?,?,?)',
      [undo.id, undo.entryId, undo.payload, undo.createdAtMs, undo.expiresAtMs],
    );
  }

  Future<void> deletePendingUndo(String id) async {
    db._exec('DELETE FROM pending_undo WHERE id = ?', [id]);
  }

  Future<List<PendingUndo>> expiredUndos() async {
    final rows = db.query(
      'SELECT * FROM pending_undo WHERE expires_at_ms <= ? ORDER BY created_at_ms ASC',
      [DateTime.now().millisecondsSinceEpoch],
    );
    return rows.map(_pendingUndoFromRow).toList();
  }

  // ---------------------------------------------------------------------------
  // Households and devices
  // ---------------------------------------------------------------------------

  Stream<List<Household>> watchHouseholds() => db
      .watchQuery('SELECT * FROM households ORDER BY created_at_ms ASC')
      .map((rows) => rows.map(_householdFromRow).toList());

  Future<void> upsertHousehold(Household household) async {
    db._exec(
      'INSERT INTO households (id, name, owner_id, created_at_ms, member_count) VALUES (?,?,?,?,?) '
      'ON CONFLICT(id) DO UPDATE SET name=excluded.name, member_count=excluded.member_count',
      [
        household.id,
        household.name,
        household.ownerId,
        household.createdAtMs,
        household.memberCount,
      ],
    );
  }

  Stream<List<DeviceRecord>> watchDevices(String householdId) => db
      .watchQuery('SELECT * FROM devices WHERE household_id = ?', [householdId])
      .map((rows) => rows.map(_deviceFromRow).toList());

  Future<void> upsertDevice(DeviceRecord device) async {
    db._exec(
      'INSERT INTO devices (id, household_id, user_id, platform, fcm_token, last_seen_ms, revoked_at_ms) '
      'VALUES (?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET fcm_token=excluded.fcm_token, '
      'last_seen_ms=excluded.last_seen_ms, revoked_at_ms=excluded.revoked_at_ms',
      [
        device.id,
        device.householdId,
        device.userId,
        device.platform,
        device.fcmToken,
        device.lastSeenMs,
        device.revokedAtMs,
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Row mappers
  // ---------------------------------------------------------------------------

  LedgerEntry _entryFromRow(Map<String, Object?> row) => LedgerEntry(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        userId: row['user_id'] as String? ?? '',
        type: EntryType.values.firstWhere(
          (t) => t.name == row['type'],
          orElse: () => EntryType.expense,
        ),
        amountMinor: (row['amount_minor'] as int?) ?? 0,
        categoryId: row['category_id'] as String?,
        note: row['note'] as String?,
        paymentSource: row['payment_source'] == 'pocket'
            ? PaymentSource.pocket
            : PaymentSource.house,
        occurredAtMs: (row['occurred_at_ms'] as int?) ?? 0,
        createdAtDeviceMs: (row['created_at_device_ms'] as int?) ?? 0,
        tzOffsetMinutes: (row['tz_offset_minutes'] as int?) ?? 120,
        serverReceivedAtMs: row['server_received_at_ms'] as int?,
        reversalOf: row['reversal_of'] as String?,
        replacesEntryId: row['replaces_entry_id'] as String?,
        billId: row['bill_id'] as String?,
        goalId: row['goal_id'] as String?,
        settlesForUserId: row['settles_for_user_id'] as String?,
        exceptional: (row['exceptional'] as int?) == 1,
        important: (row['important'] as int?) == 1,
        clockSkew: (row['clock_skew'] as int?) == 1,
        status: EntryStatus.values.firstWhere(
          (s) => s.name == row['status'],
          orElse: () => EntryStatus.pending,
        ),
        attachmentPath: row['attachment_path'] as String?,
        imageHash: row['image_hash'] as String?,
        splits: _splitsFromJson(row['splits'] as String?),
      );

  List<Split> _splitsFromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List;
      return [
        for (final item in decoded)
          if (item is Map)
            Split.fromJson(Map<String, Object?>.from(item)),
      ];
    } on Object {
      return const [];
    }
  }

  Category _categoryFromRow(Map<String, Object?> row) => Category(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        name: row['name'] as String? ?? '',
        iconKey: row['icon_key'] as String? ?? 'dot',
        colorKey: row['color_key'] as String? ?? 'terracotta',
        kind: CategoryKind.values.firstWhere(
          (k) => k.name == row['kind'],
          orElse: () => CategoryKind.expense,
        ),
        archived: (row['archived'] as int?) == 1,
      );

  Bill _billFromRow(Map<String, Object?> row) => Bill(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        templateId: row['template_id'] as String? ?? '',
        period: row['period'] as String? ?? '',
        amountMinor: (row['amount_minor'] as int?) ?? 0,
        dueDay: (row['due_day'] as int?) ?? 1,
        dueAtMs: (row['due_at_ms'] as int?) ?? 0,
        status: BillStatus.values.firstWhere(
          (s) => s.name == row['status'],
          orElse: () => BillStatus.pending,
        ),
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        paidEntryId: row['paid_entry_id'] as String?,
        duplicateFlag: (row['duplicate_flag'] as int?) == 1,
        duplicateOf: row['duplicate_of'] as String?,
        version: (row['version'] as int?) ?? 1,
      );

  BillTemplate _templateFromRow(Map<String, Object?> row) => BillTemplate(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        name: row['name'] as String? ?? '',
        iconKey: row['icon_key'] as String? ?? 'doc',
        categoryId: row['category_id'] as String?,
        dueMode: BillDueMode.values.firstWhere(
          (m) => m.name == row['due_mode'],
          orElse: () => BillDueMode.dayOfMonth,
        ),
        dueDay: (row['due_day'] as int?) ?? 1,
        remindDaysBefore: (row['remind_days_before'] as int?) ?? 3,
        estimateMode: EstimateMode.values.firstWhere(
          (m) => m.name == row['estimate_mode'],
          orElse: () => EstimateMode.average3,
        ),
        estimateMinor: row['estimate_minor'] as int?,
        defaultSource: row['default_source'] == 'pocket'
            ? PaymentSource.pocket
            : PaymentSource.house,
        version: (row['version'] as int?) ?? 1,
        archived: (row['archived'] as int?) == 1,
        updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
      );

  Budget _budgetFromRow(Map<String, Object?> row) => Budget(
        householdId: row['household_id'] as String? ?? '',
        scope: row['scope'] as String? ?? 'total',
        categoryId: row['category_id'] as String?,
        limitMinor: (row['limit_minor'] as int?) ?? 0,
        version: (row['version'] as int?) ?? 1,
        updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
      );

  Goal _goalFromRow(Map<String, Object?> row) => Goal(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        name: row['name'] as String? ?? '',
        targetMinor: (row['target_minor'] as int?) ?? 0,
        currentMinor: (row['current_minor'] as int?) ?? 0,
        version: (row['version'] as int?) ?? 1,
        archived: (row['archived'] as int?) == 1,
        iconKey: row['icon_key'] as String? ?? 'jar',
      );

  Comment _commentFromRow(Map<String, Object?> row) => Comment(
        id: row['id'] as String,
        entryId: row['entry_id'] as String? ?? '',
        authorId: row['author_id'] as String? ?? '',
        body: row['body'] as String? ?? '',
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        serverReceivedAtMs: row['server_received_at_ms'] as int?,
      );

  Notification _notificationFromRow(Map<String, Object?> row) => Notification(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        recipientId: row['recipient_id'] as String? ?? '',
        kind: NotificationKind.values.firstWhere(
          (k) => k.name == row['kind'],
          orElse: () => NotificationKind.system,
        ),
        title: row['title'] as String? ?? '',
        body: row['body'] as String? ?? '',
        entryId: row['entry_id'] as String?,
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        readAtMs: row['read_at_ms'] as int?,
        firedAtMs: row['fired_at_ms'] as int?,
        deliveredAtMs: row['delivered_at_ms'] as int?,
        silent: (row['silent'] as int?) == 1,
        scheduledForMs: (row['scheduled_for_ms'] as int?) ?? 0,
      );

  OutboxItem _outboxFromRow(Map<String, Object?> row) => OutboxItem(
        id: row['id'] as String,
        op: row['op'] as String? ?? '',
        payload: row['payload'] as String? ?? '{}',
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        attempts: (row['attempts'] as int?) ?? 0,
        nextAttemptAtMs: (row['next_attempt_at_ms'] as int?) ?? 0,
        state: row['state'] as String? ?? 'pending',
        lastError: row['last_error'] as String?,
      );

  MetaRow _metaFromRow(Map<String, Object?> row) => MetaRow(
        key: row['key'] as String? ?? '',
        value: row['value'] as String? ?? '',
        updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
      );

  PairingCode _pairingFromRow(Map<String, Object?> row) => PairingCode(
        householdId: row['household_id'] as String,
        codeHash: row['code_hash'] as String? ?? '',
        expiresAtMs: (row['expires_at_ms'] as int?) ?? 0,
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        usedAtMs: row['used_at_ms'] as int?,
        attempts: (row['attempts'] as int?) ?? 0,
        lockedUntilMs: row['locked_until_ms'] as int?,
        version: (row['version'] as int?) ?? 1,
      );

  PendingUndo _pendingUndoFromRow(Map<String, Object?> row) => PendingUndo(
        id: row['id'] as String,
        entryId: row['entry_id'] as String? ?? '',
        payload: row['payload'] as String? ?? '{}',
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        expiresAtMs: (row['expires_at_ms'] as int?) ?? 0,
      );

  Household _householdFromRow(Map<String, Object?> row) => Household(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        ownerId: row['owner_id'] as String? ?? '',
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        memberCount: (row['member_count'] as int?) ?? 1,
      );

  DeviceRecord _deviceFromRow(Map<String, Object?> row) => DeviceRecord(
        id: row['id'] as String,
        householdId: row['household_id'] as String? ?? '',
        userId: row['user_id'] as String? ?? '',
        platform: row['platform'] as String? ?? 'android',
        fcmToken: row['fcm_token'] as String?,
        lastSeenMs: (row['last_seen_ms'] as int?) ?? 0,
        revokedAtMs: row['revoked_at_ms'] as int?,
      );
}
