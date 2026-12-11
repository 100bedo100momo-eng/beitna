// فحص على جهاز حقيقي (لا على المحاكي): يهدف إلى تأكيد أن دفتر كبيرة
// يبقى سريعًا بما يكفي على هاتف منخفض المواصفات.
import 'dart:io';

import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/ledger/report_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/sync/reconciliation.dart';
import 'package:baytna/core/time/billing_clock.dart';
import 'package:baytna/data/local/app_database.dart';
import 'package:baytna/data/local/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry entry(int index) => LedgerEntry(
      id: UuidV7.next(),
      householdId: 'household-1',
      userId: index.isEven ? 'user-ahmed' : 'user-rana',
      type: EntryType.expense,
      amountMinor: 25 + (index % 40),
      categoryId: 'cat-${index % 6}',
      occurredAtMs: DateTime.utc(2026, 3, 1).millisecondsSinceEpoch + index * 60000,
      createdAtDeviceMs: DateTime.utc(2026, 3, 1).millisecondsSinceEpoch,
      tzOffsetMinutes: 120,
    );

void main() {
  late Directory temp;
  late AppDatabase database;
  late LocalStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('baytna-perf-');
    database = await AppDatabase.open(filePath: '${temp.path}/perf.db');
    store = LocalStore(database);
  });

  tearDown(() async {
    database.db.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('دفتر ٢٬٠٠٠ صفًا: الكتابة والاستعلامات ونشر التقرير', () async {
    const count = 2000;
    final entries = List.generate(count, (index) => entry(index));
    final writeTimer = Stopwatch()..start();
    await store.upsertEntries(entries);
    writeTimer.stop();

    final readTimer = Stopwatch()..start();
    final stored = await store.entries('household-1');
    readTimer.stop();
    expect(stored.length, count);

    final reportTimer = Stopwatch()..start();
    final window = monthWindowFor(DateTime.utc(2026, 3, 15).millisecondsSinceEpoch);
    final report = buildMonthReport(
      entries: stored,
      window: window,
      previousMonthStartUtcMs: 0,
      previousMonthEndUtcMs: 0,
      previousYearStartUtcMs: 0,
      previousYearEndUtcMs: 0,
      categoryNames: const {},
    );
    reportTimer.stop();
    expect(report.expenses, stored.fold<int>(0, (sum, item) => sum + item.amountMinor));

    // عتبات سخيفة على جهاز حقيقي؛ الهدف هو رصد الانحراف لا اختبار الحد.
    expect(writeTimer.elapsedMilliseconds, lessThan(15000));
    expect(readTimer.elapsedMilliseconds, lessThan(5000));
    expect(reportTimer.elapsedMilliseconds, lessThan(3000));
  });

  test('التحقق من الصحة الأسرع من سبع ثوانٍ على دفتر كامل', () {
    final entries = List.generate(500, (index) => entry(index));
    final timer = Stopwatch()..start();
    final checksum = ledgerChecksum(entries);
    timer.stop();
    expect(checksum, hasLength(32));
    expect(timer.elapsedMilliseconds, lessThan(2000));
  });
}
