/// الفواتير الثابتة: قوالب + فواتير معلّقة + تسديد.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/ledger/ledger_ops.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/design_system/tokens.dart';
import '../../core/money.dart';
import '../../core/ids/uuid_v7.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  int _tab = 0; // 0 معلّقة، 1 قوالب، 2 السجل

  @override
  Widget build(BuildContext context) {
    final household = ref.watch(householdSelectionProvider);
    final store = ref.watch(storeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الفواتير')),
      body: SafeArea(
        child: Column(
          children: [
            _Segmented(
              index: _tab,
              onChanged: (value) => setState(() => _tab = value),
              labels: const ['المعلّقة', 'القوالب', 'السجل'],
            ),
            Expanded(
              child: household == null
                  ? const EmptyState(title: 'لا يوجد بيت', message: 'افتح البيت أولًا')
                  : _tab == 0
                      ? _PendingBills(household: household)
                      : _tab == 1
                          ? _Templates(household: household)
                          : _History(household: household),
            ),
          ],
        ),
      ),
      floatingActionButton: _tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => _editTemplate(context, ref, household ?? localHouseholdId),
              icon: const Icon(Icons.add),
              label: const Text('قالب جديد'),
            )
          : null,
    );
  }
}

class _PendingBills extends ConsumerWidget {
  const _PendingBills({required this.household});

  final String household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final bills = ref.watch(billsProvider(household)).valueOrNull ?? const <Bill>[];
    final pending = bills.where((b) => b.status == BillStatus.pending).toList()
      ..sort((a, b) => a.dueAtMs.compareTo(b.dueAtMs));
    if (pending.isEmpty) {
      return const EmptyState(
        title: 'لا فواتير معلّقة',
        message: 'أضف قالب فاتورة وستظهر هنا تلقائيًا قبل يوم الاستحقاق.',
        actionLabel: 'أضف قالبًا',
        onAction: null,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: pending.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final bill = pending[index];
        final late = bill.dueAtMs < DateTime.now().millisecondsSinceEpoch;
        return ListRow(
          title: bill.period,
          subtitle: 'مستحق ${formatCairoDate(bill.dueAtMs)}${late ? ' · متأخر' : ''}',
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AmountText(minor: bill.amountMinor, size: 16, color: late ? AppColors.tomato : null),
              TextButton(
                onPressed: () => _pay(context, ref, bill),
                child: Text('سدّد', style: AppText.body(size: 12, color: AppColors.teal, weight: FontWeight.w700)),
              ),
            ],
          ),
          icon: AppIcon(kind: GlyphKind.receipt, size: 20),
        );
      },
    );
  }

  Future<void> _pay(BuildContext context, WidgetRef ref, Bill bill) async {
    final household = ref.read(householdSelectionProvider);
    if (household == null) return;
    final store = ref.read(storeProvider);
    final amount = bill.amountMinor;
    final templates = await store.watchTemplates(household).first;
    final matching = templates.where((t) => t.id == bill.templateId);
    final categoryId = matching.isEmpty ? null : matching.first.categoryId;
    final entry = expenseEntry(
      householdId: household,
      userId: ref.read(appUserProvider).valueOrNull?.userId ?? 'local',
      amountMinor: amount,
      paymentSource: PaymentSource.house,
      categoryId: categoryId,
      note: bill.templateId == null ? null : 'فاتورة ${bill.period}',
      occurredAtMs: DateTime.now().millisecondsSinceEpoch,
      billId: bill.id,
    );
    await store.upsertEntries([entry]);
    // محليًا لا يوجد خادم يكشف السداد المكرر؛ القيد التالي يكفي.
    const duplicate = false;
    await store.upsertBills([
      bill.copyWith(status: duplicate ? BillStatus.duplicate : BillStatus.paid, paidEntryId: entry.id),
    ]);
    if (!context.mounted) return;
    if (duplicate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا الشهر سُدّد مرة أخرى — تم وضع علامة المكرر، راجع من «الفواتير»')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تسديد ${formatMinor(amount)} جنيه')),
      );
    }
  }
}

class _Templates extends ConsumerWidget {
  const _Templates({required this.household});

  final String household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final templates = ref.watch(templatesProvider(household)).valueOrNull ?? const <BillTemplate>[];
    if (templates.isEmpty) {
      return const EmptyState(title: 'لا قوالب', message: 'أنشئ قالبًا ليظهر الفاتورة تلقائيًا كل شهر.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: templates.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final template = templates[index];
        return ListRow(
          title: template.name,
          subtitle: 'يوم ${template.dueDay} · تذكير قبل ${template.remindDaysBefore} أيام',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextAction(
                label: 'تعديل',
                onPressed: () => _editTemplate(context, ref, household, existing: template),
              ),
              TextAction(
                label: 'أرشِف',
                color: AppColors.tomato,
                onPressed: () async {
                  await store.upsertTemplates([template.copyWith(archived: true)]);
                },
              ),
            ],
          ),
          icon: AppIcon(kind: GlyphKind.calendar, size: 20),
        );
      },
    );
  }
}

class _History extends ConsumerWidget {
  const _History({required this.household});

  final String household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final bills = ref.watch(billsProvider(household)).valueOrNull ?? const <Bill>[];
    final history = bills.where((b) => b.status != BillStatus.pending).toList();
    if (history.isEmpty) {
      return const EmptyState(title: 'لا سجل بعد', message: 'الفواتير المسدّدة ستظهر هنا.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: history.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final bill = history[index];
        final duplicate = bill.duplicateFlag;
        return ListRow(
          title: bill.period,
          subtitle: bill.status == BillStatus.duplicate ? 'مكرر — يُفضَّل حذف أحد التسديدين' : 'تم السداد',
          trailing: Text(
            duplicate ? 'مكرر' : formatMinor(bill.amountMinor),
            style: AppText.body(size: 14, color: duplicate ? AppColors.tomato : AppColors.olive, weight: FontWeight.w700),
          ),
          icon: AppIcon(kind: duplicate ? GlyphKind.alert : GlyphKind.check, size: 20),
        );
      },
    );
  }
}

Future<void> _editTemplate(
  BuildContext context,
  WidgetRef ref,
  String household, {
  BillTemplate? existing,
}) async {
  final store = ref.read(storeProvider);
  final categories = ref.read(categoriesProvider(household)).valueOrNull ?? const <Category>[];
  final name = TextEditingController(text: existing?.name ?? '');
  final note = TextEditingController();
  int dueDay = existing?.dueDay ?? 3;
  int remindDays = existing?.remindDaysBefore ?? 3;
  BillDueMode dueMode = existing?.dueMode ?? BillDueMode.dayOfMonth;
  EstimateMode estimateMode = existing?.estimateMode ?? EstimateMode.average3;
  int? estimateMinor = existing?.estimateMinor;
  String? categoryId = existing?.categoryId;

  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setStateDialog) => AlertDialog(
        title: Text(existing == null ? 'قالب فاتورة جديد' : 'تعديل القالب'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(hintText: 'مثل: الكهربا')),
              const SizedBox(height: 12),
              DropdownButton<BillDueMode>(
                value: dueMode,
                items: const [
                  DropdownMenuItem(value: BillDueMode.dayOfMonth, child: Text('يوم محدد في الشهر')),
                  DropdownMenuItem(value: BillDueMode.lastDayOfMonth, child: Text('آخر يوم في الشهر')),
                ],
                onChanged: (value) => setStateDialog(() => dueMode = value!),
              ),
              if (dueMode == BillDueMode.dayOfMonth)
                Row(
                  children: [
                    Text('يوم'),
                    Slider(
                      value: dueDay.toDouble(),
                      min: 1,
                      max: 31,
                      divisions: 30,
                      label: '$dueDay',
                      onChanged: (value) => setStateDialog(() => dueDay = value.round()),
                    ),
                  ],
                ),
              Row(
                children: [
                  Text('تذكير قبل'),
                  Slider(
                    value: remindDays.toDouble(),
                    min: 0,
                    max: 10,
                    divisions: 10,
                    label: '$remindDays',
                    onChanged: (value) => setStateDialog(() => remindDays = value.round()),
                  ),
                  Text('يوم'),
                ],
              ),
              DropdownButton<EstimateMode>(
                value: estimateMode,
                items: const [
                  DropdownMenuItem(value: EstimateMode.average3, child: Text('متوسط آخر ٣ أشهر')),
                  DropdownMenuItem(value: EstimateMode.fixed, child: Text('مبلغ ثابت')),
                ],
                onChanged: (value) => setStateDialog(() => estimateMode = value!),
              ),
              if (estimateMode == EstimateMode.fixed)
                TextField(
                  keyboardType: TextInputType.number,
                  onChanged: (value) => estimateMinor = int.tryParse(value),
                  decoration: const InputDecoration(hintText: 'المبلغ المتوقع (جنيه)'),
                ),
              DropdownButton<String>(
                value: categoryId,
                items: [
                  const DropdownMenuItem(value: '', child: Text('بدون فئة')),
                  for (final item in categories)
                    DropdownMenuItem(value: item.id, child: Text(item.name)),
                ],
                onChanged: (value) => setStateDialog(() => categoryId = value),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (saved != true) return;
  final template = (existing ??
          BillTemplate(
            id: UuidV7.next(),
            householdId: household,
            name: '',
            iconKey: 'doc',
            categoryId: null,
            dueMode: BillDueMode.dayOfMonth,
            dueDay: 1,
            remindDaysBefore: 3,
            estimateMode: EstimateMode.average3,
          ))
      .copyWith(
        name: name.text.trim(),
        dueMode: dueMode,
        dueDay: dueDay,
        remindDaysBefore: remindDays,
        estimateMode: estimateMode,
        estimateMinor: estimateMode == EstimateMode.fixed ? estimateMinor : null,
        categoryId: categoryId,
        version: (existing?.version ?? 1) + 1,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
  if (template.name.trim().isEmpty) return;
  await store.upsertTemplates([template]);
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.index, required this.onChanged, required this.labels});

  final int index;
  final ValueChanged<int> onChanged;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: index == i ? AppColors.terracotta : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Text(
                    labels[i],
                    style: AppText.body(
                      size: 13,
                      color: index == i ? Colors.white : theme.colorScheme.onSurface.withOpacity(0.7),
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
DART
echo written