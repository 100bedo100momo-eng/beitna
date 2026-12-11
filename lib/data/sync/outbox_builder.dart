/// ينشئ عنصر Outbox لعملية معيّنة، بحيث يظهر العمل محليًا فورًا
/// ويُرسَل لاحقًا بالترتيب نفسه.
library;

import 'dart:convert';

import '../../core/ids/uuid_v7.dart';
import '../../core/models/models.dart';

/// الأسماء المنطقية للعمليات التي يفهمها `apply_operation` في schema.sql.
class OutboxOp {
  const OutboxOp._();

  static const String entryUpsert = 'entry.upsert';
  static const String entryReversal = 'entry.reversal';
  static const String categoryUpsert = 'category.upsert';
  static const String templateUpsert = 'template.upsert';
  static const String billUpsert = 'bill.upsert';
  static const String budgetUpsert = 'budget.upsert';
  static const String goalUpsert = 'goal.upsert';
  static const String commentCreate = 'comment.create';
  static const String notificationCreate = 'notification.create';
  static const String deviceRegister = 'device.register';
}

OutboxItem outboxForEntry(LedgerEntry entry) {
  final isReversal = entry.type == EntryType.reversal;
  return OutboxItem(
    id: UuidV7.next(),
    op: isReversal ? OutboxOp.entryReversal : OutboxOp.entryUpsert,
    payload: jsonEncode(entry.toJson()),
    createdAtMs: DateTime.now().millisecondsSinceEpoch,
  );
}

OutboxItem outboxForCategory(Category category) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.categoryUpsert,
      payload: jsonEncode(category.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForTemplate(BillTemplate template) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.templateUpsert,
      payload: jsonEncode(template.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForBill(Bill bill) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.billUpsert,
      payload: jsonEncode(bill.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForBudget(Budget budget) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.budgetUpsert,
      payload: jsonEncode(budget.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForGoal(Goal goal) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.goalUpsert,
      payload: jsonEncode(goal.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForComment(Comment comment) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.commentCreate,
      payload: jsonEncode(comment.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForNotification(Notification notification) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.notificationCreate,
      payload: jsonEncode(notification.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

OutboxItem outboxForDevice(DeviceRecord device) => OutboxItem(
      id: UuidV7.next(),
      op: OutboxOp.deviceRegister,
      payload: jsonEncode(device.toJson()),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
