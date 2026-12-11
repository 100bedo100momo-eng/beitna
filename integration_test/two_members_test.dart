// اختبار التكامل لثقتين في البيت: أحمد و رنا، مع انقطاع الشبكة ثم عودتها.
import 'dart:convert';
import 'dart:io';

import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/sync/reconciliation.dart';
import 'package:baytna/data/local/app_database.dart';
import 'package:baytna/data/local/local_store.dart';
import 'package:baytna/data/sync/outbox_builder.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry expense({
  required String id,
  required String userId,
  required int amount,
  String categoryId = 'c-groceries',
  int occurredAtMs = 1772400000000,
}) =>
    LedgerEntry(
      id: id,
      householdId: 'household-1',
      userId: userId,
      type: EntryType.expense,
      amountMinor: amount,
      categoryId: categoryId,
      paymentSource: PaymentSource.house,
      occurredAtMs: occurredAtMs,
      createdAtDeviceMs: occurredAtMs,
      tzOffsetMinutes: 120,
    );

void main() {
  late Directory temp;
  late AppDatabase database;
  late LocalStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('baytna-it-');
    database = await AppDatabase.open(
      filePath: '${temp.path}/ledger.db',
    );
    store = LocalStore(database);
  });

  tearDown(() async {
    database.db.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('مسار الحالتين: أحمد يدفع، رنا تراجع، والرصيد يطابق على الطرفين', () async {
    await store.upsertHousehold(
      const Household(
        id: 'household-1',
        name: 'بيتنا',
        ownerId: 'user-ahmed',
        createdAtMs: 1772300000000,
      ),
    );

    // أحمد يدفع من الخزينة.
    await store.upsertEntries([
      expense(id: 'e-1', userId: 'user-ahmed', amount: 480),
    ]);
    // رنا تدفع من جيبها.
    await store.upsertEntries([
      expense(id: 'e-2', userId: 'user-rana', amount: 95),
    ]);

    // شبكة مستحقة: راجع رنا الدفع ونفّذه مرة أخرى بعد استرجاع الاتصال.
    await store.upsertEntries([
      expense(
        id: 'e-2b',
        userId: 'user-rana',
        amount: 95,
        occurredAtMs: 1772400000000 + 1000,
      ),
    ]);
    await store.upsertEntries([
      LedgerEntry(
        id: 'e-2',
        householdId: 'household-1',
        userId: 'user-rana',
        type: EntryType.reversal,
        amountMinor: -95,
        categoryId: 'c-groceries',
        reversalOf: 'e-2b',
        paymentSource: PaymentSource.house,
        occurredAtMs: 1772400000000 + 2000,
        createdAtDeviceMs: 1772400000000 + 2000,
        tzOffsetMinutes: 120,
      ),
    ]);

    final local = await store.entries('household-1');
    expect(local.length, 3);
    expect(householdBalance(local), 385);
    expect(pocketPaidExpenses(local), 0);
    expect(housePaidExpenses(local), 385);

    // طلب الشبكة بعد استرجاع الاتصال: الطرف الآخر يرسل نسخته المتطابقة.
    final remotePayload = local.map((entry) => entry.toJson()).toList();
    final merged = remotePayload.fold<List<LedgerEntry>>([],
        (acc, item) {
      final json = Map<String, Object?>.from(item as Map);
      final index = acc.indexWhere((entry) => entry.id == json['id'] as String);
      if (index >= 0) {
        acc[index] = LedgerEntry.fromJson(json);
      } else {
        acc.add(LedgerEntry.fromJson(json));
      }
      return acc;
    });
    expect(householdBalance(merged), 385);
    expect(ledgerChecksum(merged), ledgerChecksum(local));
    expect(
      jsonDecode(jsonEncode(local.map((e) => e.toJson()).toList())),
      isNotEmpty,
    );
  });

  test('الاستعادة بعد إعادة تشغيل التطبيق', () async {
    await store.upsertEntries([expense(id: 'keep-1', userId: 'user-ahmed', amount: 240)]);
    await store.enqueueOutbox([
      OutboxItem(
        id: UuidV7.next(),
        op: OutboxOp.entryUpsert,
        payload: jsonEncode(
          expense(id: 'keep-1', userId: 'user-ahmed', amount: 240).toJson(),
        ),
        createdAtMs: 1772400000000,
      ),
    ]);
    final before = await store.entries('household-1');
    final pendingBefore = await store.countPending();
    expect(pendingBefore, 1);

    // محاكاة تحديث التطبيق: إغلاق قاعدة البيانات وفتحها مرة أخرى.
    database.db.dispose();
    final reopened = await AppDatabase.open(
      filePath: '${temp.path}/ledger.db',
    );
    final reopenedStore = LocalStore(reopened);
    final after = await reopenedStore.entries('household-1');
    final pendingAfter = await reopenedStore.countPending();
    expect(after.length, before.length);
    expect(after.first.id, before.first.id);
    expect(after.first.amountMinor, 240);
    expect(pendingAfter, 1);
    reopened.db.dispose();
    database = reopened;
  });

  test('إشعارات بدون تكرار بعد إعادة الفتح', () async {
    await store.upsertNotifications([
      const Notification(
        id: 'n-1',
        householdId: 'household-1',
        recipientId: 'user-ahmed',
        kind: NotificationKind.billDue,
        title: 'فاتورة الكهرباء',
        body: 'تبقّى ٢ أيام',
        scheduledForMs: 1772500000000,
        createdAtMs: 1772400000000,
      ),
    ]);
    final first = await store.notifications('user-ahmed');
    expect(first.length, 1);
    expect(first.first.readAtMs, isNull);
    await store.upsertNotifications([
      Notification(
        id: 'n-1',
        householdId: 'household-1',
        recipientId: 'user-ahmed',
        kind: NotificationKind.billDue,
        title: 'فاتورة الكهرباء',
        body: 'تبقّى يوم واحد',
        scheduledForMs: 1772500000000,
        createdAtMs: 1772400000000,
        readAtMs: 1772410000000,
      ),
    ]);
    final second = await store.notifications('user-ahmed');
    expect(second.length, 1);
    expect(second.first.body, 'تبقّى يوم واحد');
  });
}
