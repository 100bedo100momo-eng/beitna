/// التقارير: شهري / مخصص / سنوي، مع مقارنة الطرفين وتصدير.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/ledger/report_math.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/charts/charts.dart';
import '../../ui/design_system/tokens.dart';
import '../../ui/icons/app_icons.dart';
import '../../core/money.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  MonthWindow _window = monthWindowFor(DateTime.now().millisecondsSinceEpoch);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final categories = ref.watch(categoriesProvider(household ?? '')).valueOrNull ?? const <Category>[];
    final names = {for (final category in categories) category.id: category.name};
    final report = buildMonthReport(
      entries: entries,
      window: _window,
      previousMonthStartUtcMs: _window.previous.startUtcMs,
      previousMonthEndUtcMs: _window.previous.endUtcMs,
      previousYearStartUtcMs: _window.previousYear.startUtcMs,
      previousYearEndUtcMs: _window.previousYear.endUtcMs,
      categoryNames: names,
    );
    final outliers = suggestOutliers(entries: entries, categoryNames: names);

    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير'),
        actions: [
          IconButton(
            onPressed: () => _export(context, ref, report),
            icon: const Icon(Icons.share_outlined),
            tooltip: 'تصدير',
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _MonthSelector(window: _window, onSelected: (value) => setState(() => _window = value)),
            const SizedBox(height: 20),
            _SummaryCard(report: report),
            const SizedBox(height: 16),
            if (report.expenses == 0)
              const EmptyState(
                title: 'لا توجد مصروفات',
                message: 'لم يُسجَّل أي مصروف في هذا الشهر.',
              )
            else ...[
              Text('التوزيع حسب الفئات', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              SizedBox(
                height: 170,
                child: DonutChart(
                  slices: [
                    for (final item in report.categories.take(8))
                      DonutSlice(
                        value: item.totalMinor.toDouble(),
                        color: _colorFor(item.categoryId),
                        label: item.name,
                      ),
                  ],
                  centerLabel: 'أكبر ٨ فئات',
                ),
              ),
              const SizedBox(height: 16),
              Text('مِن صرف أكثر', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              if (report.spenders.isEmpty)
                const ListRow(title: 'لا بيانات')
              else
                for (final spender in report.spenders.take(3))
                  ListRow(
                    title: spender.userId.isEmpty ? 'غير معروف' : spender.userId,
                    subtitle: 'وُدع ${formatMinor(spender.depositedMinor)}',
                    trailing: Text(
                      '${spender.sharePercent}٪',
                      style: AppText.amount(size: 15, color: AppColors.terracotta),
                    ),
                  ),
              const SizedBox(height: 16),
              Text('أكبر ١٠ مصروفات', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              for (final entry in report.topExpenses.take(10))
                ListRow(
                  title: entry.note ?? 'مصروف',
                  subtitle: '${formatCairoDate(entry.occurredAtMs)}',
                  trailing: AmountText(minor: entry.amountMinor, size: 15),
                  icon: AppIcon(kind: glyphForKey(entry.categoryId ?? 'other').kind, size: 18),
                ),
              const SizedBox(height: 16),
              Text('استثنائي ومهم', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              if (report.exceptional.isEmpty && report.important.isEmpty && outliers.isEmpty)
                const ListRow(title: 'لا توصيات في هذا الشهر')
              else ...[
                for (final suggestion in outliers.take(5))
                  ListRow(
                    title: 'امنح علامة «استثنائي»؟ ${suggestion.categoryName}',
                    subtitle: 'المبلغ ${formatMinor(suggestion.amountMinor)} مقابل متوسط الفئة ${formatMinor(suggestion.categoryAverageMinor)}',
                    trailing: Text('×${suggestion.ratio.toStringAsFixed(1)}', style: AppText.amount(size: 14, color: AppColors.honey)),
                    icon: AppIcon(kind: GlyphKind.sparkle, size: 18, color: AppColors.honey),
                  ),
                for (final entry in report.important)
                  ListRow(
                    title: entry.note ?? 'عملية مهمّة',
                    trailing: AmountText(minor: entry.amountMinor, size: 15),
                    icon: AppIcon(kind: GlyphKind.sparkle, size: 18, color: AppColors.honey),
                  ),
              ],
              const SizedBox(height: 16),
              Text('مقارنة', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              ListRow(
                title: 'الشهر السابق',
                subtitle: 'مصروفات ${formatMinor(report.previousMonthExpenses)}',
                trailing: Text(
                  '${report.previousMonthExpenses == 0 ? '—' : '${((report.expenses - report.previousMonthExpenses) / (report.previousMonthExpenses == 0 ? 1 : report.previousMonthExpenses) * 100).round()}%'}',
                  style: AppText.body(size: 14, color: AppColors.terracotta),
                ),
              ),
              ListRow(
                title: 'الشهر نفسه العام الماضي',
                subtitle: 'مصروفات ${formatMinor(report.previousYearExpenses)}',
                trailing: Text('${report.previousYearExpenses == 0 ? '—' : '${((report.expenses - report.previousYearExpenses) / (report.previousYearExpenses == 0 ? 1 : report.previousYearExpenses) * 100).round()}%'}'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _colorFor(String categoryId) {
    const palette = [AppColors.terracotta, AppColors.teal, AppColors.honey, AppColors.rose, AppColors.olive, AppColors.mint];
    var hash = 0;
    for (final unit in categoryId.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  Future<void> _export(BuildContext context, WidgetRef ref, MonthReport report) async {
    await Share.share(monthReportCsv(report));
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report});

  final MonthReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Column(
        children: [
          Row(
            children: [
              _SummaryStat('الإيداعات', formatMinor(report.deposits), AppColors.olive),
              _SummaryStat('المصروفات', formatMinor(report.expenses), AppColors.terracotta),
              _SummaryStat('الصافي', formatMinor(report.net, showSign: true), AppColors.teal),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${report.categories.length} فئة · ${report.topExpenses.length} أكبر عملية · '
            'أكثر يوم: ${formatCairoDate(report.busiestDayStartMs)}',
            style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65)),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.6))),
          const SizedBox(height: 4),
          Text(value, style: AppText.amount(size: 17, color: color, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({required this.window, required this.onSelected});

  final MonthWindow window;
  final ValueChanged<MonthWindow> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: SurfaceCard(
            onTap: () => onSelected(window.previous),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Text(
                '${window.year} / ${window.month.toString().padLeft(2, '0')}',
                style: AppText.display(size: 18),
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () => onSelected(window.previous),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          onPressed: () => onSelected(window.next),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}
