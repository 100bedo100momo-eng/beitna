import 'dart:io';

import 'package:baytna/core/ids/uuid_v5.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/data/local/app_database.dart';
import 'package:baytna/data/local/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

Bill billFor({
  required String templateId,
  required String period,
  int amount = 450,
  BillStatus status = BillStatus.pending,
  String? paidEntryId,
}) =>
    Bill(
      id: deterministicBillId(templateId, period),
      householdId: 'household-1',
      templateId: templateId,
      period: period,
      amountMinor: amount,
      dueDay: 10,
      dueAtMs: 1772400000000,
      status: status,
      createdAtMs: 1772400000000,
      paidEntryId: paidEntryId,
    );

void main() {
  late Directory temp;
  late AppDatabase database;
  late LocalStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('baytna-bills-');
    database = await AppDatabase.open(filePath: '${temp.path}/bills.db');
    store = LocalStore(database);
  });

  tearDown(() async {
    database.db.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('كل شهر له معرّف ثابت، وإعادة التوليد لا تكرّر الفاتورة', () async {
    const templateId = 'template-electric';
    final march = billFor(templateId: templateId, period: '2026-03');
    final april = billFor(templateId: templateId, period: '2026-04');
    expect(march.id, isNot(april.id));
    expect(march.id, deterministicBillId(templateId, '2026-03'));
    expect(march.id, '79e1c8c5-fea1-52d8-8312-c9d0d0ce19b1');

    await store.upsertBills([march, april]);
    await store.upsertBills([billFor(templateId: templateId, period: '2026-03')]);

    final bills = await store.bills('household-1');
    expect(bills.length, 2);
    expect(bills.where((bill) => bill.templateId == templateId).length, 2);
  });

  test('فاتورة شهرية واحدة تُدفع مرة واحدة', () async {
    const templateId = 'template-water';
    await store.upsertBills([
      billFor(templateId: templateId, period: '2026-03'),
      billFor(templateId: templateId, period: '2026-04'),
    ]);
    await store.upsertBills([
      billFor(
        templateId: templateId,
        period: '2026-03',
        status: BillStatus.paid,
        paidEntryId: 'entry-paid-1',
      ),
    ]);
    final bills = await store.bills('household-1');
    final paid = bills.where((bill) => bill.status == BillStatus.paid).toList();
    expect(paid.length, 1);
    expect(paid.first.paidEntryId, 'entry-paid-1');
    expect(bills.firstWhere((bill) => bill.period == '2026-04').status,
        BillStatus.pending);
  });

  test('المبلغ المعاد ربطه يظهر في قائمة «تم الدفع»', () async {
    final paid = billFor(
      templateId: 't',
      period: '2026-02',
      status: BillStatus.paid,
      paidEntryId: 'e-42',
    );
    await store.upsertBills([paid]);
    final bills = await store.bills('household-1');
    expect(bills.single.paidEntryId, 'e-42');
    expect(bills.single.status, BillStatus.paid);
  });
}
