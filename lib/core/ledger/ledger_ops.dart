/// Constructors for ledger rows.
///
/// Centralised so every caller (UI, tests, sync replay) produces rows with the
/// same defaults: ids generated before the write, `created_at_device` stamped
/// locally, `server_received_at` left `null` until the server answers.
library;

import '../ids/uuid_v7.dart';
import '../models/models.dart';
import '../money.dart';
import 'split_math.dart';

int nowUtcMs() => DateTime.now().millisecondsSinceEpoch;

/// Device UTC offset in minutes (used for diagnostics and clock-skew checks).
int currentTzOffsetMinutes() {
  final offset = DateTime.now().timeZoneOffset.inMinutes;
  return offset;
}

/// Builds a deposit row.
LedgerEntry depositEntry({
  required String householdId,
  required String userId,
  required int amountMinor,
  String? note,
  int? occurredAtMs,
  bool important = false,
  bool exceptional = false,
}) {
  return LedgerEntry(
    id: UuidV7.next(),
    householdId: householdId,
    userId: userId,
    type: EntryType.deposit,
    amountMinor: amountMinor,
    categoryId: null,
    note: note,
    paymentSource: PaymentSource.house,
    occurredAtMs: occurredAtMs ?? nowUtcMs(),
    createdAtDeviceMs: nowUtcMs(),
    tzOffsetMinutes: currentTzOffsetMinutes(),
    important: important,
    exceptional: exceptional,
  );
}

/// Builds an expense row, optionally split across categories.
LedgerEntry expenseEntry({
  required String householdId,
  required String userId,
  required int amountMinor,
  required PaymentSource paymentSource,
  String? categoryId,
  String? note,
  List<Split> splits = const [],
  int? occurredAtMs,
  bool exceptional = false,
  bool important = false,
  String? billId,
}) {
  final effectiveSplits =
      splits.isNotEmpty ? splits : (categoryId == null ? const <Split>[] : <Split>[Split(categoryId: categoryId, amountMinor: amountMinor)]);
  return LedgerEntry(
    id: UuidV7.next(),
    householdId: householdId,
    userId: userId,
    type: EntryType.expense,
    amountMinor: amountMinor,
    categoryId: categoryId,
    note: note,
    paymentSource: paymentSource,
    occurredAtMs: occurredAtMs ?? nowUtcMs(),
    createdAtDeviceMs: nowUtcMs(),
    tzOffsetMinutes: currentTzOffsetMinutes(),
    exceptional: exceptional,
    important: important,
    billId: billId,
    splits: effectiveSplits,
  );
}

/// Builds the row that reimburses [memberId] for pocket spending.
LedgerEntry settlementEntry({
  required String householdId,
  required String userId,
  required String memberId,
  required int amountMinor,
  String? note,
  int? occurredAtMs,
}) {
  if (amountMinor < 0) {
    throw ArgumentError.value(amountMinor, 'amountMinor', 'settlement cannot be negative');
  }
  return LedgerEntry(
    id: UuidV7.next(),
    householdId: householdId,
    userId: userId,
    type: EntryType.settlement,
    amountMinor: amountMinor,
    note: note ?? 'تسوية مع $memberId',
    paymentSource: PaymentSource.house,
    occurredAtMs: occurredAtMs ?? nowUtcMs(),
    createdAtDeviceMs: nowUtcMs(),
    tzOffsetMinutes: currentTzOffsetMinutes(),
    settlesForUserId: memberId,
  );
}

/// Builds the opposite of [original].
LedgerEntry reversalOf(LedgerEntry original) {
  return LedgerEntry(
    id: UuidV7.next(),
    householdId: original.householdId,
    userId: original.userId,
    type: EntryType.reversal,
    amountMinor: -original.amountMinor,
    categoryId: original.categoryId,
    note: original.note,
    paymentSource: original.paymentSource,
    occurredAtMs: original.occurredAtMs,
    createdAtDeviceMs: nowUtcMs(),
    tzOffsetMinutes: currentTzOffsetMinutes(),
    serverReceivedAtMs: null,
    reversalOf: original.id,
    billId: original.billId,
    goalId: original.goalId,
    exceptional: original.exceptional,
    important: original.important,
    splits: original.splits,
  );
}

/// The pair produced by an edit: a reversal of the old row plus the corrected
/// row. Both are written in one local transaction and leave the outbox in the
/// same order, so the other phone sees "old removed, new added".
List<LedgerEntry> editEntries(
  LedgerEntry original, {
  required int amountMinor,
  String? categoryId,
  String? note,
  List<Split> splits = const [],
  int? occurredAtMs,
  bool exceptional = false,
  bool important = false,
}) {
  final reversal = reversalOf(original);
  final replacement = LedgerEntry(
    id: UuidV7.next(),
    householdId: original.householdId,
    userId: original.userId,
    type: EntryType.expense,
    amountMinor: amountMinor,
    categoryId: categoryId,
    note: note,
    paymentSource: original.paymentSource,
    occurredAtMs: occurredAtMs ?? original.occurredAtMs,
    createdAtDeviceMs: nowUtcMs(),
    tzOffsetMinutes: currentTzOffsetMinutes(),
    replacesEntryId: original.id,
    billId: original.billId,
    goalId: original.goalId,
    exceptional: exceptional,
    important: important,
    splits: splits.isNotEmpty
        ? splits
        : (categoryId == null
            ? const []
            : [
                Split(
                  categoryId: categoryId,
                  amountMinor: amountMinor,
                ),
              ]),
  );
  return [reversal, replacement];
}

/// Amount of [entry] as a non-negative number for display.
int displayAmount(LedgerEntry entry) => entry.amountMinor.abs();

/// Convenience used by widgets: `Money` of a row.
Money moneyOf(LedgerEntry entry) => Money(entry.amountMinor);
