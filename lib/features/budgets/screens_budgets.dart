/// الميزانيات والأهداف.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../data/sync/outbox_builder.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/icons/app_icons.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final window = monthWindowFor(DateTime.now().millisecondsSinceEpoch);
    final monthExpenses = entries
        .where((e) =>
            e.type == EntryType.expense &&
            e.occurredAtMs >= window.startUtcMs &&
            e.occurredAtMs < window.endUtcMs)
        .fold<int>(0, (sum, e) => sum + e.amountMinor);

    return Scaffold(
      appBar: AppBar(title: const Text('الميزانيات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _TotalBudgetCard(
              spent: monthExpenses,
              limit: ref.watch(totalBudgetProvider).valueOrNull,
              onEdit: () => _editTotal(context, ref),
            ),
            const SizedBox(height: 20),
            Text('حدود الفئات', style: AppText.display(size: 18)),
            const SizedBox(height: 8),
            if (household == null)
              const ListRow(title: 'لا يوجد بيت', subtitle: 'افتح البيت أولًا')
            else
              _CategoryBudgets(household: household, spent: monthExpenses),
            const SizedBox(height: 24),
            SurfaceCard(
              color: AppColors.honey.withOpacity(0.14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'التنبيه يتقدّم عند ٨٠٪ من الحد، ويُعلَن عند الوصول إلى ١٠٠٪. '
                  'الرصيد لا يمنع التسجيل، بل يظهر باللون الأحمر.',
                  style: AppText.roman(size: 13, color: AppColors.honey),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editTotal(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final value = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حدّ الشهر'),
        content: TextField(
          controller: controller,
          keyboard: TextInputType.number,
          decoration: const InputDecoration(hintText: 'مثل ١٢٠٠٠'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null || value <= 0) return;
    final store = ref.read(storeProvider);
    final existing = ref.read(totalBudgetProvider).valueOrNull;
    await store.upsertBudgets([
      Budget(
        householdId: ref.read(householdSelectionProvider)!,
        scope: 'total',
        limitMinor: value,
        version: (existing?.version ?? 0) + 1,
      ),
    ]);
    await store.enqueueOutbox([outboxForBudget(Budget(
      householdId: ref.read(householdSelectionProvider)!,
      scope: 'total',
      limitMinor: value,
      version: (existing?.version ?? 0) + 1,
    ))]);
    ref.read(syncEngineProvider).syncNow();
  }
}

String _categoryName(List<Category> categories, String? id) {
  for (final category in categories) {
    if (category.id == id) return category.name;
  }
  return 'فئة';
}

class _TotalBudgetCard extends StatelessWidget {
  const _TotalBudgetCard({required this.spent, required this.limit, required this.onEdit});

  final int spent;
  final Budget? limit;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = limit?.limitMinor ?? 0;
    final ratio = total <= 0 ? 0.0 : (spent / total).clamp(0.0, 1.0);
    final percent = total <= 0 ? 0 : ((spent * 100) / total).round();
    final color = percent >= 100
        ? AppColors.tomato
        : percent >= 80
            ? AppColors.honey
            : AppColors.teal;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('الميزانية الشاملة', style: AppText.body(size: 15, weight: FontWeight.w600)),
              const Spacer(),
              TextAction(label: 'تعديل', onPressed: onEdit),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            total == 0 ? 'لا يوجد حدّ شهري محدد' : 'من أصل ${formatMinor(total)}',
            style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65)),
          ),
          const SizedBox(height: 8),
          ProgressBar(value: ratio, color: color),
          const SizedBox(height: 8),
          Text(
            '$percent٪',
            style: AppText.amount(size: 22, color: color),
          ),
        ],
      ),
    );
  }
}

class _CategoryBudgets extends ConsumerWidget {
  const _CategoryBudgets({required this.household, required this.spent});

  final String household;
  final int spent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final budgets = ref.watch(budgetsProvider(household)).valueOrNull ?? const <Budget>[];
    final categories = ref.watch(categoriesProvider(household)).valueOrNull ?? const <Category>[];
    final categoryBudgets = budgets.where((b) => b.scope == 'category').toList();
    if (categoryBudgets.isEmpty) {
      return ListRow(
        title: 'لا حدود للفئات',
        subtitle: 'يمكنك ضبط حدّ شهري لكل فئة مثل «أكل» أو «نت»',
        onTap: () {},
      );
    }
    return Column(
      children: [
        for (final budget in categoryBudgets)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SurfaceCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _categoryName(categories, budget.categoryId),
                      style: AppText.body(size: 14, weight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${formatMinor(budget.limitMinor)}',
                    style: AppText.amount(size: 15, color: AppColors.terracotta),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(householdSelectionProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final goals = ref.watch(goalsProvider(household ?? '')).valueOrNull ?? const <Goal>[];
    return Scaffold(
      appBar: AppBar(title: const Text('الأهداف')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            if (household == null)
              const EmptyState(title: 'لا يوجد بيت', message: 'افتح البيت أولًا')
            else if (goals.isEmpty)
              EmptyState(
                title: 'لا أهداف بعد',
                message: 'عيّن هدفًا مشتركًا — جهاز، رحلة، أو طوارئ — وسيُحسب تقدّمه تلقائيًا من التحويلات.',
                actionLabel: 'أضف هدفًا',
                onAction: () => _createGoal(context, ref),
              )
            else
              for (final goal in goals)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _GoalCard(
                    goal: goal,
                    current: goalBalance(entries, goal.id),
                    onDeposit: () => _transfer(context, ref, goal.id, 'deposit'),
                    onWithdraw: () => _transfer(context, ref, goal.id, 'withdrawal'),
                  ),
                ),
            const SizedBox(height: 24),
            Text(
              'التحويل إلى الهدف لا يُحسب مصروفًا: يبقى داخل البيت.',
              textAlign: TextAlign.center,
              style: AppText.label(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createGoal(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final target = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('هدف جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: controller, decoration: const InputDecoration(hintText: 'اسم الهدف')),
            const SizedBox(height: 12),
            TextField(
              controller: target,
              keyboard: TextInputType.number,
              decoration: const InputDecoration(hintText: 'المبلغ المطلوب (جنيه)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('التالي'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final amount = int.tryParse(target.text);
    if (amount == null || amount <= 0) return;
    final household = ref.read(householdSelectionProvider);
    final goal = Goal(
      id: UuidV7.newId(),
      householdId: household ?? '',
      name: name,
      targetMinor: amount,
      currentMinor: 0,
      iconKey: 'jar',
    );
    await ref.read(storeProvider).upsertGoals([goal]);
    await ref.read(storeProvider).enqueueOutbox([outboxForGoal(goal)]);
    ref.read(syncEngineProvider).syncNow();
  }

  Future<void> _transfer(BuildContext context, WidgetRef ref, String goalId, String kind) async {
    final controller = TextEditingController();
    final value = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(kind == 'deposit' ? 'إيداع في الهدف' : 'سحب من الهدف'),
        content: TextField(
          controller: controller,
          keyboard: TextInputType.number,
          decoration: const InputDecoration(hintText: 'المبلغ (جنيه)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (value == null || value <= 0) return;
    final household = ref.read(householdSelectionProvider);
    if (household == null) return;
    final entry = LedgerEntry(
      id: UuidV7.newId(),
      householdId: household,
      userId: ref.read(appUserProvider).valueOrNull?.userId ?? 'local',
      type: kind == 'deposit' ? EntryType.goalDeposit : EntryType.goalWithdrawal,
      amountMinor: value,
      goalId: goalId,
      occurredAtMs: DateTime.now().millisecondsSinceEpoch,
      createdAtDeviceMs: DateTime.now().millisecondsSinceEpoch,
      tzOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
      paymentSource: PaymentSource.house,
    );
    await ref.read(storeProvider).upsertEntries([entry]);
    await ref.read(storeProvider).enqueueOutbox([outboxForEntry(entry)]);
    ref.read(syncEngineProvider).syncNow();
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    required this.current,
    required this.onDeposit,
    required this.onWithdraw,
  });

  final Goal goal;
  final int current;
  final VoidCallback onDeposit;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = goal.targetMinor <= 0 ? 0.0 : (current / goal.targetMinor).clamp(0.0, 1.0);
    final remaining = goal.targetMinor - current;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(kind: GlyphKind.jar, size: 22, color: AppColors.teal),
              const SizedBox(width: 10),
              Expanded(child: Text(goal.name, style: AppText.display(size: 18))),
              Text(
                '${formatMinor(current)}',
                style: AppText.amount(size: 18, color: AppColors.teal),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ProgressBar(
            value: ratio,
            color: ratio >= 1 ? AppColors.olive : AppColors.teal,
            label: remaining > 0
                ? 'تبقّى ${formatMinor(remaining)} جنيه'
                : 'تم الوصول إلى الهدف 🎉',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SoftButton(
                  label: 'إيداع',
                  color: AppColors.teal,
                  onPressed: onDeposit,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SoftButton(
                  label: 'سحب',
                  color: AppColors.olive,
                  onPressed: onWithdraw,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
DART
echo written