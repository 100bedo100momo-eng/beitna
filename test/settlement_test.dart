import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/ledger/ledger_ops.dart';
import 'package:baytna/core/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settlement returns pocket spending to the treasury', () {
    final pocket = LedgerEntry(
      id: 'b',
      householdId: 'h',
      userId: 'u1',
      type: EntryType.expense,
      amountMinor: 120,
      paymentSource: PaymentSource.pocket,
      occurredAtMs: 1700000000000,
      createdAtDeviceMs: 1700000000000,
      tzOffsetMinutes: 120,
    );
    final settlement = settlementEntry(
      householdId: 'h',
      userId: 'u2',
      memberId: 'u1',
      amountMinor: 120,
      occurredAtMs: 1700000001000,
    );
    final entries = [pocket, settlement];
    expect(memberEntitlement(entries, 'u1'), 0);
    expect(householdBalance(entries), -120);
  });

  test('settlement cannot be negative', () {
    expect(
      () => settlementEntry(
        householdId: 'h',
        userId: 'u2',
        memberId: 'u1',
        amountMinor: -5,
        occurredAtMs: 1700000000000,
      ),
      throwsArgumentError,
    );
  });

  test('reversal of a settlement restores the entitlement', () {
    final pocket = LedgerEntry(
      id: 'b',
      householdId: 'h',
      userId: 'u1',
      type: EntryType.expense,
      amountMinor: 120,
      paymentSource: PaymentSource.pocket,
      occurredAtMs: 1700000000000,
      createdAtDeviceMs: 1700000000000,
      tzOffsetMinutes: 120,
    );
    final settlement = settlementEntry(
      householdId: 'h',
      userId: 'u2',
      memberId: 'u1',
      amountMinor: 120,
      occurredAtMs: 1700000001000,
    );
    final reversal = reversalOf(settlement);
    expect(reversal.type, EntryType.reversal);
    expect(reversal.amountMinor, -120);
    expect(memberEntitlement([pocket, settlement, reversal], 'u1'), 120);
  });

  test('editing an expense produces a correction pair', () {
    final original = LedgerEntry(
      id: 'a',
      householdId: 'h',
      userId: 'u1',
      type: EntryType.expense,
      amountMinor: 200,
      categoryId: 'c1',
      occurredAtMs: 1700000000000,
      createdAtDeviceMs: 1700000000000,
      tzOffsetMinutes: 120,
    );
    final pair = editEntries(
      original,
      amountMinor: 250,
      categoryId: 'c2',
      exceptional: false,
      important: false,
    );
    expect(pair.length, 2);
    final reversal = pair.first;
    final replacement = pair.last;
    expect(reversal.type, EntryType.reversal);
    expect(reversal.reversalOf, original.id);
    expect(replacement.amountMinor, 250);
    expect(replacement.categoryId, 'c2');
    expect(replacement.replacesEntryId, original.id);
    final entries = [original, ...pair];
    expect(householdBalance(entries), -250);
  });
}
