/// Monthly reports computed entirely in Dart (no network, no chart library).
///
/// The SQL counterpart is `report_month()` in `supabase/schema.sql`; both
/// return the same numbers and the golden test in `test/` asserts it.
library;

import 'dart:math';

import '../models/models.dart';
import '../time/billing_clock.dart';
import 'ledger_math.dart';

/// One line of the "who spent the most" ranking.
class SpenderRank {
  const SpenderRank({
    required this.userId,
    required this.spentMinor,
    required this.depositedMinor,
    required this.sharePercent,
  });

  final String userId;
  final int spentMinor;
  final int depositedMinor;
  final int sharePercent;
}

/// Aggregated spend for one category.
class CategoryTotal {
  const CategoryTotal({
    required this.categoryId,
    required this.name,
    required this.totalMinor,
    required this.count,
    required this.previousMinor,
  });

  final String categoryId;
  final String name;
  final int totalMinor;
  final int count;
  final int previousMinor;

  int get delta => totalMinor - previousMinor;
  bool get increased => delta > 0;
}

/// Full month report.
class MonthReport {
  const MonthReport({
    required this.window,
    required this.deposits,
    required this.expenses,
    required this.net,
    required this.housePaidExpenses,
    required this.pocketExpenses,
    required this.settlements,
    required this.goalDeposits,
    required this.goalWithdrawals,
    required this.spenders,
    required this.categories,
    required this.topExpenses,
    required this.busiestDaySpend,
    required this.busiestDayStartMs,
    required this.exceptional,
    required this.important,
    required this.outliers,
    required this.previousMonthExpenses,
    required this.previousYearExpenses,
    required this.exceptionalTotal,
    required this.importantTotal,
  });

  final MonthWindow window;
  final int deposits;
  final int expenses;
  final int net;
  final int housePaidExpenses;
  final int pocketExpenses;
  final int settlements;
  final int goalDeposits;
  final int goalWithdrawals;
  final List<SpenderRank> spenders;
  final List<CategoryTotal> categories;
  final List<LedgerEntry> topExpenses;
  final int busiestDaySpend;
  final int busiestDayStartMs;
  final List<LedgerEntry> exceptional;
  final List<LedgerEntry> important;
  final List<OutlierSuggestion> outliers;
  final int previousMonthExpenses;
  final int previousYearExpenses;
  final int exceptionalTotal;
  final int importantTotal;
}

/// Builds a report for one Cairo month.
///
/// [categoryNames] maps category id → display name; missing names fall back to
/// the id so an archived category never breaks a report.
MonthReport buildMonthReport({
  required List<LedgerEntry> entries,
  required MonthWindow window,
  required int previousMonthStartUtcMs,
  required int previousMonthEndUtcMs,
  required int previousYearStartUtcMs,
  required int previousYearEndUtcMs,
  required Map<String, String> categoryNames,
}) {
  final inMonth = entries
      .where((e) => inWindow(e, startUtcMs: window.startUtcMs, endUtcMs: window.endUtcMs))
      .toList();
  final byId = {for (final entry in entries) entry.id: entry};
  // Expenses corrected inside the window are already netted out of the totals;
  // the lists below must leave them out too.
  final reversedIds = <String>{
    for (final e in inMonth)
      if (e.type == EntryType.reversal && e.reversalOf != null) e.reversalOf!,
  };
  bool isLiveExpense(LedgerEntry e) => e.type == EntryType.expense && !reversedIds.contains(e.id);

  var deposits = 0;
  var expenses = 0;
  var housePaid = 0;
  var pocketPaid = 0;
  var settlements = 0;
  var goalDeposits = 0;
  var goalWithdrawals = 0;
  var exceptionalTotal = 0;
  var importantTotal = 0;

  final spendByUser = <String, int>{};
  final depositByUser = <String, int>{};
  final categoryTotals = <String, int>{};
  final categoryCounts = <String, int>{};

  for (final entry in inMonth) {
    switch (entry.type) {
      case EntryType.deposit:
        deposits += entry.amountMinor;
        depositByUser[entry.userId] =
            (depositByUser[entry.userId] ?? 0) + entry.amountMinor;
        break;
      case EntryType.expense:
        expenses += entry.amountMinor;
        if (entry.isHousePaid) housePaid += entry.amountMinor;
        if (entry.isPocketPaid) pocketPaid += entry.amountMinor;
        spendByUser[entry.userId] =
            (spendByUser[entry.userId] ?? 0) + entry.amountMinor;
        for (final split in entry.effectiveSplits) {
          if (split.amountMinor <= 0) continue;
          categoryTotals[split.categoryId] =
              (categoryTotals[split.categoryId] ?? 0) + split.amountMinor;
          categoryCounts[split.categoryId] =
              (categoryCounts[split.categoryId] ?? 0) + 1;
        }
        if (entry.exceptional) exceptionalTotal += entry.amountMinor;
        if (entry.important) importantTotal += entry.amountMinor;
        break;
      case EntryType.settlement:
        settlements += entry.amountMinor;
        break;
      case EntryType.goalDeposit:
        goalDeposits += entry.amountMinor;
        break;
      case EntryType.goalWithdrawal:
        goalWithdrawals += entry.amountMinor;
        break;
      case EntryType.reversal:
        final original = entry.reversalOf == null ? null : byId[entry.reversalOf];
        final categoryId = entry.categoryId ?? original?.categoryId;
        if (entry.magnitude > 0) {
          expenses -= entry.magnitude;
          if (original != null) {
            if (original.isHousePaid) housePaid -= entry.magnitude;
            if (original.isPocketPaid) pocketPaid -= entry.magnitude;
            final owner = original.userId;
            spendByUser[owner] = (spendByUser[owner] ?? 0) - entry.magnitude;
          }
          if (categoryId != null) {
            categoryTotals[categoryId] =
                (categoryTotals[categoryId] ?? 0) - entry.magnitude;
            categoryCounts[categoryId] =
                max(0, (categoryCounts[categoryId] ?? 0) - 1).toInt();
          }
          if (entry.exceptional) exceptionalTotal -= entry.magnitude;
          if (entry.important) importantTotal -= entry.magnitude;
        }
        break;
    }
  }

  final previousCategoryTotals = <String, int>{};
  for (final entry in entries) {
    if (entry.type != EntryType.expense) continue;
    if (entry.occurredAtMs < previousMonthStartUtcMs ||
        entry.occurredAtMs >= previousMonthEndUtcMs) {
      continue;
    }
    for (final split in entry.effectiveSplits) {
      if (split.amountMinor <= 0) continue;
      previousCategoryTotals[split.categoryId] =
          (previousCategoryTotals[split.categoryId] ?? 0) + split.amountMinor;
    }
  }

  final categoryList = <CategoryTotal>[];
  for (final item in categoryTotals.entries) {
    final id = item.key;
    final total = item.value;
    if (total == 0 && (categoryCounts[id] ?? 0) == 0) continue;
    categoryList.add(
      CategoryTotal(
        categoryId: id,
        name: categoryNames[id] ?? id,
        totalMinor: total,
        count: categoryCounts[id] ?? 0,
        previousMinor: previousCategoryTotals[id] ?? 0,
      ),
    );
  }
  categoryList.sort((a, b) => b.totalMinor.compareTo(a.totalMinor));

  final spenders = <SpenderRank>[];
  final allUsers = {...spendByUser.keys, ...depositByUser.keys};
  for (final userId in allUsers) {
    final spent = spendByUser[userId] ?? 0;
    spenders.add(
      SpenderRank(
        userId: userId,
        spentMinor: spent,
        depositedMinor: depositByUser[userId] ?? 0,
        sharePercent: expenses <= 0
            ? 0
            : ((spent * 100) / expenses).round().clamp(0, 100).toInt(),
      ),
    );
  }
  spenders.sort((a, b) => b.spentMinor.compareTo(a.spentMinor));

  final topExpenses = inMonth.where(isLiveExpense).toList()
    ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));
  final top = topExpenses.take(10).toList();

  final perDay = <int, int>{};
  for (final entry in inMonth.where(isLiveExpense)) {
    final dayStart = cairoDayStart(entry.occurredAtMs);
    perDay[dayStart] = (perDay[dayStart] ?? 0) + entry.amountMinor;
  }
  var busiestSpend = 0;
  var busiestStart = cairoDayStart(window.startUtcMs);
  for (final item in perDay.entries) {
    if (item.value > busiestSpend) {
      busiestSpend = item.value;
      busiestStart = item.key;
    }
  }

  final exceptional =
      inMonth.where((e) => e.exceptional && isLiveExpense(e)).toList();
  final important =
      inMonth.where((e) => e.important && isLiveExpense(e)).toList();

  return MonthReport(
    window: window,
    deposits: deposits,
    expenses: expenses,
    net: deposits - expenses,
    housePaidExpenses: housePaid,
    pocketExpenses: pocketPaid,
    settlements: settlements,
    goalDeposits: goalDeposits,
    goalWithdrawals: goalWithdrawals,
    spenders: spenders,
    categories: categoryList,
    topExpenses: top,
    busiestDaySpend: busiestSpend,
    busiestDayStartMs: busiestStart,
    exceptional: exceptional,
    important: important,
    outliers: const [],
    previousMonthExpenses: _expensesBetween(
      entries,
      previousMonthStartUtcMs,
      previousMonthEndUtcMs,
    ),
    previousYearExpenses: _expensesBetween(
      entries,
      previousYearStartUtcMs,
      previousYearEndUtcMs,
    ),
    exceptionalTotal: exceptionalTotal,
    importantTotal: importantTotal,
  );
}

/// Detects expenses that are more than three times their category average.
///
/// Suggestions are advisory only: the user decides whether to flag the row as
/// "استثنائي". At least three expenses in the category are required, otherwise
/// a single big purchase would always be flagged.
List<OutlierSuggestion> suggestOutliers({
  required List<LedgerEntry> entries,
  required Map<String, String> categoryNames,
  int minimumCategoryEntries = 3,
  double factor = 3,
}) {
  final byCategory = <String, List<LedgerEntry>>{};
  for (final entry in entries) {
    if (entry.type != EntryType.expense) continue;
    for (final split in entry.effectiveSplits) {
      if (split.amountMinor <= 0) continue;
      byCategory.putIfAbsent(split.categoryId, () => []).add(entry);
    }
  }
  final suggestions = <OutlierSuggestion>[];
  for (final item in byCategory.entries) {
    final list = item.value;
    if (list.length < minimumCategoryEntries) continue;
    for (final entry in list) {
      final others = list.where((e) => e.id != entry.id).toList();
      if (others.length < 2) continue;
      final average = others.fold<int>(0, (sum, e) => sum + e.amountMinor) ~/ others.length;
      if (average <= 0) continue;
      final ratio = entry.amountMinor / average;
      if (ratio >= factor) {
        suggestions.add(
          OutlierSuggestion(
            entryId: entry.id,
            categoryId: item.key,
            categoryName: categoryNames[item.key] ?? item.key,
            amountMinor: entry.amountMinor,
            categoryAverageMinor: average,
            ratio: ratio,
          ),
        );
      }
    }
  }
  suggestions.sort((a, b) => b.ratio.compareTo(a.ratio));
  return suggestions;
}

int _expensesBetween(List<LedgerEntry> entries, int startUtcMs, int endUtcMs) {
  var total = 0;
  for (final entry in entries) {
    if (entry.type != EntryType.expense) continue;
    if (entry.occurredAtMs < startUtcMs || entry.occurredAtMs >= endUtcMs) continue;
    total += entry.amountMinor;
  }
  for (final entry in entries) {
    if (entry.type != EntryType.reversal) continue;
    if (entry.occurredAtMs < startUtcMs || entry.occurredAtMs >= endUtcMs) continue;
    total -= entry.magnitude;
  }
  return total;
}

/// Cairo calendar-day start for [utcMs] (midnight).
int cairoDayStart(int utcMs) => cairoToUtcMs(
      cairoDateTime(utcMs).year,
      cairoDateTime(utcMs).month,
      cairoDateTime(utcMs).day,
    );

/// CSV export of one month, built locally (decision 32). Amounts are integer
/// piastres (decision 16), and category names are always quoted so commas in
/// names cannot break the columns.
String monthReportCsv(MonthReport report, [String? monthLabel]) {
  String cell(String value) => '"${value.replaceAll('"', '""')}"';
  final buffer = StringBuffer()
    ..writeln('التصنيف,المبلغ (قرش),عدد البنود,الشهر السابق (قرش)');
  for (final category in report.categories) {
    buffer.writeln(
      '${cell(category.name)},${category.totalMinor},${category.count},${category.previousMinor}',
    );
  }
  if (monthLabel != null) {
    buffer.writeln('${cell('الشهر')},${cell(monthLabel)}');
  }
  return buffer.toString();
}
