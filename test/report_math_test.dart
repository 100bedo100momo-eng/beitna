import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ledger/report_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/time/billing_clock.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry entry({
  String id = '',
  EntryType type = EntryType.expense,
  int amount = 100,
  int occurredAtMs = 1700000000000,
  String userId = 'u1',
  PaymentSource source = PaymentSource.house,
  String? categoryId,
  String? goalId,
  String? settlesFor,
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
    occurredAtMs: occurredAtMs,
    createdAtDeviceMs: occurredAtMs,
    tzOffsetMinutes: 120,
    goalId: goalId,
    settlesForUserId: settlesFor,
    exceptional: exceptional,
    important: important,
  );
}

void main() {
  test('month totals ignore entries outside the window', () {
    final window = MonthWindow(
      year: 2026,
      month: 3,
      startUtcMs: DateTime.utc(2026, 2, 28, 22).millisecondsSinceEpoch,
      endUtcMs: DateTime.utc(2026, 3, 31, 22).millisecondsSinceEpoch,
    );
    final entries = [
      entry(id: 'in', occurredAtMs: DateTime.utc(2026, 3, 10).millisecondsSinceEpoch),
      entry(
        id: 'out',
        occurredAtMs: DateTime.utc(2026, 4, 1, 0, 1).millisecondsSinceEpoch,
      ),
    ];
    final report = buildMonthReport(
      entries: entries,
      window: window,
      previousMonthStartUtcMs: 0,
      previousMonthEndUtcMs: 0,
      previousYearStartUtcMs: 0,
      previousYearEndUtcMs: 0,
      categoryNames: const {},
    );
    expect(report.expenses, 100);
    expect(report.previousMonthExpenses, 0);
    expect(report.previousYearExpenses, 0);
  });

  test('exceptional and important lists are separated', () {
    const window = MonthWindow(
      year: 2026,
      month: 3,
      startUtcMs: 0,
      endUtcMs: 1 << 50, // wide enough for 2026 timestamps (ms)
    );
    final entries = [
      entry(id: 'a', amount: 100, exceptional: true),
      entry(id: 'b', amount: 50, important: true),
      entry(id: 'c', amount: 25),
    ];
    final report = buildMonthReport(
      entries: entries,
      window: window,
      previousMonthStartUtcMs: 0,
      previousMonthEndUtcMs: 0,
      previousYearStartUtcMs: 0,
      previousYearEndUtcMs: 0,
      categoryNames: const {},
    );
    expect(report.exceptional.map((item) => item.id), ['a']);
    expect(report.important.map((item) => item.id), ['b']);
  });

  test('busiest day is the most expensive Cairo day', () {
    const window = MonthWindow(
      year: 2026,
      month: 3,
      startUtcMs: 0,
      endUtcMs: 1 << 50, // wide enough for 2026 timestamps (ms)
    );
    final entries = [
      entry(id: 'a', amount: 40, occurredAtMs: DateTime.utc(2026, 3, 2).millisecondsSinceEpoch),
      entry(id: 'b', amount: 90, occurredAtMs: DateTime.utc(2026, 3, 3).millisecondsSinceEpoch),
    ];
    final report = buildMonthReport(
      entries: entries,
      window: window,
      previousMonthStartUtcMs: 0,
      previousMonthEndUtcMs: 0,
      previousYearStartUtcMs: 0,
      previousYearEndUtcMs: 0,
      categoryNames: const {},
    );
    // The day is a Cairo calendar day: 3 March starts at 00:00 Cairo time.
    expect(report.busiestDayStartMs, cairoToUtcMs(2026, 3, 3));
    expect(report.busiestDaySpend, 90);
  });

  test('category CSV rows are stable and quoted', () {
    const window = MonthWindow(
      year: 2026,
      month: 3,
      startUtcMs: 0,
      endUtcMs: 1 << 50, // wide enough for 2026 timestamps (ms)
    );
    final report = buildMonthReport(
      entries: [
        entry(id: 'a', amount: 120, categoryId: 'cat-1'),
      ],
      window: window,
      previousMonthStartUtcMs: 0,
      previousMonthEndUtcMs: 0,
      previousYearStartUtcMs: 0,
      previousYearEndUtcMs: 0,
      categoryNames: const {'cat-1': 'سلعة، مكلفة'},
    );
    final csv = monthReportCsv(report, 'مارس ٢٠٢٦');
    expect(csv, contains('مارس ٢٠٢٦'));
    expect(csv, contains('"سلعة، مكلفة",120'));
    expect(csv.split('\n').first, contains('التصنيف'));
  });
}
