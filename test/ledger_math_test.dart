import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/time/clock.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry entry({
  String id = '',
  EntryType type = EntryType.expense,
  int amount = 100,
  String userId = 'u1',
  PaymentSource source = PaymentSource.house,
  String? categoryId,
  String? goalId,
  String? settlesFor,
  String? reversalOf,
  bool exceptional = false,
  bool important = false,
}) {
  return LedgerEntry(
    id: id.isEmpty ? UuidV7.next() : id,
    householdId: 'h',
    userId: userId,
    type: type,
    amountMinor: amount,
    categoryId: categoryId,
    paymentSource: source,
    occurredAtMs: 1700000000000,
    createdAtDeviceMs: 1700000000000,
    tzOffsetMinutes: 120,
    reversalOf: reversalOf,
    settlesForUserId: settlesFor,
    exceptional: exceptional,
    important: important,
    goalId: goalId,
  );
}

void main() {
  test('treasury balance follows the specification', () {
    final entries = [
      entry(id: 'a', type: EntryType.deposit, amount: 1000),
      entry(id: 'b', amount: 200, categoryId: 'c1'),
      entry(id: 'c', amount: 70, categoryId: 'c2'),
      entry(id: 'd', type: EntryType.goalDeposit, amount: 300, goalId: 'g'),
      entry(id: 'e', type: EntryType.settlement, amount: 150, settlesFor: 'u2'),
      entry(id: 'f', type: EntryType.goalWithdrawal, amount: 100, goalId: 'g'),
    ];
    // 1000 − 200 − 70 − 300 + 100 − 150 = 380
    expect(householdBalance(entries), 380);
  });

  test('pocket expenses do not touch the treasury', () {
    final entries = [
      entry(id: 'a', type: EntryType.deposit, amount: 500),
      entry(id: 'b', amount: 120, source: PaymentSource.pocket),
    ];
    expect(householdBalance(entries), 500);
    expect(pocketPaidExpenses(entries), 120);
  });

  test('reversal cancels the original amount', () {
    final original = entry(id: 'a', amount: 250, categoryId: 'c1');
    final reversal = entry(id: 'b', type: EntryType.reversal, amount: -250, categoryId: 'c1', reversalOf: 'a');
    final entries = [original, reversal];
    expect(householdBalance(entries), 0);
    expect(housePaidExpenses(entries), 0);
    expect(expensesInWindow(entries, 0, 1 << 40), 0);
  });

  test('reversal of a pocket expense returns the entitlement', () {
    final original = entry(id: 'a', amount: 120, source: PaymentSource.pocket, userId: 'u1');
    final reversal = entry(id: 'b', type: EntryType.reversal, amount: -120, source: PaymentSource.pocket, userId: 'u1', reversalOf: 'a');
    final entries = [original, reversal];
    expect(memberEntitlement(entries, 'u1'), 0);
  });

  test('settlement clears the entitlement', () {
    final entries = [
      entry(id: 'a', amount: 120, source: PaymentSource.pocket, userId: 'u1'),
      entry(id: 'b', type: EntryType.settlement, amount: 120, settlesFor: 'u1'),
    ];
    expect(memberEntitlement(entries, 'u1'), 0);
    expect(householdBalance(entries), -120);
  });

  test('goal balance follows transfers', () {
    final entries = [
      entry(id: 'a', type: EntryType.goalDeposit, amount: 500, goalId: 'g'),
      entry(id: 'b', type: EntryType.goalWithdrawal, amount: 200, goalId: 'g'),
    ];
    expect(goalBalance(entries, 'g'), 300);
  });

  test('clock guards', () {
    final now = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;
    expect(isTooFarInFuture(now + 23 * 3600 * 1000, nowUtcMs: now), isFalse);
    expect(isTooFarInFuture(now + 25 * 3600 * 1000, nowUtcMs: now), isTrue);
    // Spec: skew is flagged only when the drift is larger than five minutes.
    expect(compareClocks(serverUtcMs: now + 300000, deviceUtcMs: now).skewed, isFalse);
    expect(compareClocks(serverUtcMs: now + 300001, deviceUtcMs: now).skewed, isTrue);
    expect(compareClocks(serverUtcMs: now + 1000, deviceUtcMs: now).skewed, isFalse);
  });
}
