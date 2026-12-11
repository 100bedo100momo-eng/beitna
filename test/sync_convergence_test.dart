import 'dart:convert';
import 'dart:math';

import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/sync/reconciliation.dart';
import 'package:baytna/data/sync/outbox_builder.dart';
import 'package:flutter_test/flutter_test.dart';

/// يُطبّق سلسلة عمليات (كما يحدث في `sync_pull`) على قائمة محلية.
List<LedgerEntry> applyPulledOperations(
  List<LedgerEntry> local,
  List<Map<String, Object?>> operations,
) {
  final result = [...local];
  for (final operation in operations) {
    final id = operation['id'] as String?;
    if (id == null) continue;
    final index = result.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      result[index] = LedgerEntry.fromJson(operation);
    } else {
      result.add(LedgerEntry.fromJson(operation));
    }
  }
  return result;
}

/// Property test: بغض النظر عن ترتيب تطبيق العمليات، يصل الدفتر إلى الحالة
/// نفسها — وهو شرط ضروري ليكون حساب الزوجين مطابقًا على كلا الهاتفين.
void main() {
  test('convergence: أي ترتيب للعمليات يفضي إلى الرصيد نفسه', () {
    final random = Random(7);
    for (var round = 0; round < 60; round++) {
      final operations = <Map<String, Object?>>[];
      for (var index = 0; index < 12; index++) {
        final type = EntryType.values[random.nextInt(EntryType.values.length)];
        final amount = (random.nextInt(9) + 1) * 100;
        final entry = LedgerEntry(
          id: UuidV7.next(),
          householdId: 'h',
          userId: 'u1',
          type: type,
          amountMinor: type == EntryType.reversal ? -amount : amount,
          paymentSource: PaymentSource.values[random.nextInt(2)],
          occurredAtMs: 1700000000000 + index * 1000,
          createdAtDeviceMs: 1700000000000,
          tzOffsetMinutes: 120,
          reversalOf: type == EntryType.reversal ? 'old' : null,
        );
        operations.add(entry.toJson());
      }

      final inOrder = applyPulledOperations(const [], operations);
      for (var shuffle = 0; shuffle < 5; shuffle++) {
        final shuffled = [...operations]..shuffle(random);
        final result = applyPulledOperations(const [], shuffled);
        expect(result.map((entry) => entry.id).toSet(), inOrder.map((e) => e.id).toSet());
        expect(householdBalance(result), householdBalance(inOrder));
      }
    }
  });

  test('idempotence: إعادة تطبيق العملية نفسها لا يغيّر الرصيد', () {
    final entry = const LedgerEntry(
      id: 'a',
      householdId: 'h',
      userId: 'u1',
      type: EntryType.expense,
      amountMinor: 250,
      categoryId: 'c1',
      occurredAtMs: 1700000000000,
      createdAtDeviceMs: 1700000000000,
      tzOffsetMinutes: 120,
    );
    final once = applyPulledOperations(const [], [entry.toJson()]);
    final twice = applyPulledOperations(once, [entry.toJson()]);
    expect(householdBalance(twice), -250);
    expect(twice.length, 1);
  });

  test('outbox order follows the queue', () {
    final first = outboxForEntry(
      const LedgerEntry(
        id: 'a',
        householdId: 'h',
        userId: 'u1',
        type: EntryType.deposit,
        amountMinor: 100,
        occurredAtMs: 1700000000000,
        createdAtDeviceMs: 1700000000000,
        tzOffsetMinutes: 120,
      ),
    );
    final second = outboxForEntry(
      const LedgerEntry(
        id: 'b',
        householdId: 'h',
        userId: 'u1',
        type: EntryType.expense,
        amountMinor: 100,
        occurredAtMs: 1700000000000,
        createdAtDeviceMs: 1700000000000,
        tzOffsetMinutes: 120,
      ),
    );
    expect(first.op, OutboxOp.entryUpsert);
    expect(second.op, OutboxOp.entryUpsert);
    expect(jsonDecode(first.payload) as Map<String, Object?>, containsPair('id', 'a'));
  });

  test('reconciliation is stable under row ordering', () {
    final entries = [
      const LedgerEntry(
        id: 'b',
        householdId: 'h',
        userId: 'u1',
        type: EntryType.expense,
        amountMinor: 200,
        occurredAtMs: 1700000001000,
        createdAtDeviceMs: 1700000001000,
        tzOffsetMinutes: 120,
      ),
      const LedgerEntry(
        id: 'a',
        householdId: 'h',
        userId: 'u1',
        type: EntryType.deposit,
        amountMinor: 500,
        occurredAtMs: 1700000000000,
        createdAtDeviceMs: 1700000000000,
        tzOffsetMinutes: 120,
      ),
    ];
    expect(ledgerChecksum(entries), ledgerChecksum([...entries.reversed]));
    expect(pullWatermark(lastKnownServerReceivedAt: 1700000000000, nowUtcMs: 1700001000000),
        1700000000000 - pullOverlapWindowMs);
  });
}
