import 'dart:convert';
import 'dart:io';

import 'package:baytna/core/ledger/ledger_math.dart';
import 'package:baytna/core/ledger/report_math.dart';
import 'package:baytna/core/models/models.dart';
import 'package:baytna/core/sync/reconciliation.dart';
import 'package:baytna/core/time/billing_clock.dart';
import 'package:flutter_test/flutter_test.dart';

/// اختبار ذهبي مشترك: الملف نفسه يُطبق على دوال Dart وعلى `report_month`
/// في SQL (انظر supabase/tests/parity.sql). أي اختلاف في أحد الجانبين
/// يفشل الاختبار.
void main() {
  test('المجموعة الذهبية تطابق نتائج الدفتر والتقارير', () {
    final fixture = jsonDecode(
      File('test/fixtures/golden.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final windowData = fixture['window'] as Map<String, dynamic>;
    final window = MonthWindow(
      year: windowData['year'] as int,
      month: windowData['month'] as int,
      startUtcMs: windowData['start_utc_ms'] as int,
      endUtcMs: windowData['end_utc_ms'] as int,
    );
    final entries = (fixture['entries'] as List<dynamic>)
        .map((raw) => LedgerEntry.fromJson(Map<String, Object?>.from(raw as Map)))
        .toList();
    final expected = fixture['expected'] as Map<String, dynamic>;

    expect(householdBalance(entries), expected['balance'] as int);
    expect(depositsInWindow(entries, window.startUtcMs, window.endUtcMs),
        expected['deposits'] as int);
    expect(expensesInWindow(entries, window.startUtcMs, window.endUtcMs),
        expected['expenses'] as int);
    expect(housePaidExpenses(entries), expected['house_paid'] as int);
    expect(pocketPaidExpenses(entries), expected['pocket_paid'] as int);
    expect(memberEntitlement(entries, 'u2'), expected['entitlement_u2'] as int);
    expect(goalBalance(entries, 'g1'), expected['goal_balance_g1'] as int);
    expect(ledgerChecksum(entries), expected['checksum'] as String);

    final report = buildMonthReport(
      entries: entries,
      window: window,
      previousMonthStartUtcMs: window.previous.startUtcMs,
      previousMonthEndUtcMs: window.previous.endUtcMs,
      previousYearStartUtcMs: window.previousYear.startUtcMs,
      previousYearEndUtcMs: window.previousYear.endUtcMs,
      categoryNames: const {
        '33333333-3333-7333-8333-333333333333': 'كهربا',
        '44444444-4444-7444-8444-444444444444': 'خضار وفاكهة',
        '55555555-5555-7555-8555-555555555555': 'نت',
      },
    );

    expect(report.deposits, expected['deposits'] as int);
    expect(report.expenses, expected['expenses'] as int);
    expect(report.net, expected['net'] as int);
    expect(report.housePaidExpenses, expected['house_paid'] as int);
    expect(report.pocketExpenses, expected['pocket_paid'] as int);
    expect(report.settlements, expected['settlements'] as int);
    expect(report.goalDeposits, expected['goal_deposits'] as int);
    expect(report.goalWithdrawals, expected['goal_withdrawals'] as int);

    final categoryTotals = {
      for (final item in report.categories) item.categoryId: item.totalMinor,
    };
    expect(categoryTotals, expected['categories'] as Map<String, dynamic>);

    expect(
      report.topExpenses.map((entry) => entry.amountMinor).toList(),
      expected['top_expenses'] as List<dynamic>,
    );

    final spenders = {for (final item in report.spenders) item.userId: item.spentMinor};
    expect(spenders, expected['spenders'] as Map<String, dynamic>);
    expect(report.previousMonthExpenses, expected['previous_month'] as int);

    // وصف التصحيح يجب أن يظهر المبالغ القديمة والجديدة.
    final reversal = entries.firstWhere((entry) => entry.type == EntryType.reversal);
    final replacement = entries.firstWhere((entry) => entry.replacesEntryId == reversal.reversalOf);
    expect(
      describeCorrection(reversal, replacement),
      allOf(contains('200'), contains('250')),
    );
  });
}
