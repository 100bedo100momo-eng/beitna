/// الشاشة الرئيسية، إضافة عملية، وسجل العمليات.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/ids/uuid_v7.dart';
import '../../core/ledger/ledger_math.dart';
import '../../core/ledger/ledger_ops.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../core/time/clock.dart';
import '../../data/sync/outbox_builder.dart';
import '../../data/sync/sync_engine.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/painters/jar_painter.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final household = ref.watch(householdSelectionProvider);
    final sync = ref.watch(syncEngineProvider).status;
    final balance = householdBalance(entries);
    final window = currentMonthProviderOf(entries);
    final deposits = entries
        .where((e) => e.type == EntryType.deposit && e.occurredAtMs >= window.startUtcMs && e.occurredAtMs < window.endUtcMs)
        .fold<int>(0, (sum, e) => sum + e.amountMinor);
    final expenses = entries
        .where((e) => e.type == EntryType.expense && e.occurredAtMs >= window.startUtcMs && e.occurredAtMs < window.endUtcMs)
        .fold<int>(0, (sum, e) => sum + e.amountMinor);
    final recent = entries.reversed.take(5).toList();
    final ratio = balance <= 0 ? 0.0 : (balance / (balance + 3000)).clamp(0.0, 1.0);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(syncEngineProvider).syncNow(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          household == null ? 'بيتنا' : 'بيتنا',
                          style: AppText.display(size: 24),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          household == null ? 'افتح البيت لبدء الدفتر' : 'دفتر الحسابات المشترك',
                          style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                        ),
                      ],
                    ),
                  ),
                  _SyncBadge(status: sync),
                  IconButton(
                    onPressed: () => ref.read(lockControllerProvider.notifier).lock(),
                    icon: const Icon(Icons.lock_outline),
                    tooltip: 'قفل التطبيق',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(
                    painter: JarPainter(
                      fillRatio: ratio,
                      low: balance < 0,
                      pulse: (DateTime.now().millisecondsSinceEpoch % 2400) / 2400,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text('الرصيد في الخزينة', textAlign: TextAlign.center, style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65))),
              const SizedBox(height: 2),
              AmountText(
                minor: balance,
                size: 34,
                color: balance < 0 ? AppColors.tomato : null,
                useArabicDigits: ref.watch(displaySettingsProvider).useArabicDigits,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: _Stat('هذا الشهر', deposits > 0 ? '+${formatMinor(deposits)}' : '٠', AppColors.olive)),
                  Expanded(child: _Stat('مصروفات', expenses == 0 ? '٠' : formatMinor(expenses), AppColors.terracotta)),
                  Expanded(child: _Stat('الصافي', formatMinor(deposits - expenses, showSign: true), AppColors.teal)),
                ],
              ),
              const SizedBox(height: 24),
              Text('فاتورات قريبة', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              _BillsPreview(),
              const SizedBox(height: 24),
              Text('آخر العمليات', style: AppText.display(size: 18)),
              const SizedBox(height: 8),
              if (recent.isEmpty)
                EmptyState(
                  title: 'الدفتر فارغ',
                  message: 'أضف أول إيداع أو مصروف وسيظهر هنا فورًا، حتى بدون الإنترنت.',
                  actionLabel: 'أضف عملية',
                  onAction: () => context.go('/add'),
                )
              else
                Column(
                  children: [
                    for (final entry in recent)
                      ListRow(
                        title: _entryTitle(entry),
                        subtitle: _entrySubtitle(entry),
                        trailing: AmountText(
                          minor: entry.amountMinor,
                          size: 16,
                          useArabicDigits: ref.watch(displaySettingsProvider).useArabicDigits,
                        ),
                        icon: AppIcon(kind: glyphForKey(entry.categoryId ?? 'other').kind, size: 20),
                        onTap: () => context.go('/feed/${entry.id}'),
                      ),
                  ],
                ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: 'صرف',
                      icon: Icons.receipt_long_outlined,
                      onPressed: () => context.go('/add?type=expense'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SoftButton(
                      label: 'إيداع',
                      icon: Icons.arrow_upward_outlined,
                      onPressed: () => context.go('/add?type=deposit'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

MonthWindow currentMonthProviderOf(List<LedgerEntry> entries) =>
    monthWindowFor(DateTime.now().millisecondsSinceEpoch);

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65))),
          const SizedBox(height: 4),
          Text(value, style: AppText.amount(size: 17, color: color, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color) = switch (status.phase) {
      SyncPhase.syncing => ('بميزان…', AppColors.honey),
      SyncPhase.offline => ('⏳ ${status.pending}', AppColors.tomato),
      SyncPhase.review => ('مراجعة ${status.review}', AppColors.tomato),
      SyncPhase.error => ('⚠', AppColors.tomato),
      _ => (status.pending == 0 ? '✓ متزامن' : '↻ ${status.pending} بانتظار', AppColors.olive),
    };
    return Tooltip(
      message: status.message ?? '',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.16),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        child: Text(label, style: AppText.label(color: color, weight: FontWeight.w700)),
      ),
    );
  }
}

class _BillsPreview extends ConsumerWidget {
  const _BillsPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final household = ref.watch(householdSelectionProvider);
    if (household == null) {
      return const ListRow(title: 'لا يوجد بيت محدد', subtitle: 'افتح البيت أولًا');
    }
    return StreamBuilder<List<Bill>>(
      stream: store.watchBills(household),
      builder: (context, snapshot) {
        final bills = snapshot.data ?? const [];
        final pending = bills.where((b) => b.status == BillStatus.pending).take(3).toList();
        if (pending.isEmpty) {
          return const ListRow(title: 'لا توجد فواتير معلّقة', subtitle: 'ستظهر الفواتير هنا قريبًا');
        }
        return Column(
          children: [
            for (final bill in pending)
              ListRow(
                title: _billTitle(bill),
                subtitle: 'مستحق ${formatCairoDate(bill.dueAtMs)}',
                trailing: Text(
                  formatMinor(bill.amountMinor),
                  style: AppText.amount(size: 16, color: AppColors.terracotta),
                ),
              ),
          ],
        );
      },
    );
  }

  String _billTitle(Bill bill) => bill.period;
}

String _entryTitle(LedgerEntry entry) {
  switch (entry.type) {
    case EntryType.deposit:
      return 'إيداع';
    case EntryType.expense:
      return entry.note ?? (entry.categoryId ?? 'مصروف');
    case EntryType.settlement:
      return 'تسوية';
    case EntryType.goalDeposit:
      return 'تحويل إلى هدف';
    case EntryType.goalWithdrawal:
      return 'سحب من هدف';
    case EntryType.reversal:
      return 'تراجع';
  }
}

String _entrySubtitle(LedgerEntry entry) {
  final category = entry.categoryId;
  final time = formatCairoTime(entry.occurredAtMs);
  if (entry.type == EntryType.expense && entry.paymentSource == PaymentSource.pocket) {
    return 'من جيبي · $time';
  }
  return '${category == null ? 'بدون فئة' : category} · $time';
}

/// لوحة أرقام رقمية مع تنسيق الآلاف.
class NumericKeypad extends StatefulWidget {
  const NumericKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.obscure = false,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool obscure;

  @override
  State<NumericKeypad> createState() => _NumericKeypadState();
}

class _NumericKeypadState extends State<NumericKeypad> {
  String _value = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Text(
            _obscure ? '•' * _value.length : _value,
            textAlign: TextAlign.center,
            style: AppText.display(size: 28),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final digit in ['1', '2', '3'])
              _Key('$digit', () => _press(digit)),
            for (final digit in ['4', '5', '6'])
              _Key('$digit', () => _press(digit)),
            for (final digit in ['7', '8', '9'])
              _Key('$digit', () => _press(digit)),
            const _Key('٬', () => _press(','), wide: false),
            _Key('0', () => _press('0')),
            _Key('', () => widget.onBackspace(), icon: Icons.backspace_outlined),
          ],
        ),
      ],
    );
  }

  void _press(String digit) {
    if (digit == ',') {
      if (_value.contains(',') || _value.length < 4) return;
      setState(() => _value = '$_value,');
      widget.onDigit(_value.replaceAll(',', ''));
      return;
    }
    if (_value == '0' && digit == '0') return;
    setState(() => _value = '$_value$digit');
    widget.onDigit(_value);
  }
}

class _Key extends StatelessWidget {
  const _Key(this.label, this.onTap, {this.icon, this.wide = true});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.5)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: icon == null
                ? Text(label, style: AppText.display(size: 22))
                : Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }
}

class AddTransactionScreen extends ConsumerStatefulWidget {
  const AddTransactionScreen({super.key, this.initialType = 'expense'});

  final String initialType;

  @override
  ConsumerState<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  final _note = TextEditingController();
  final _search = TextEditingController();
  bool _isExpense = widget.initialType != 'deposit';
  bool _pocket = false;
  bool _exceptional = false;
  bool _important = false;
  bool _splits = false;
  int _amount = 0;
  String? _categoryId;
  int _occurredAt = 0;
  List<Split> _draftSplits = const [];
  final Map<String, int> _splitAmounts = {};

  @override
  void initState() {
    super.initState();
    _occurredAt = DateTime.now().millisecondsSinceEpoch;
  }

  @override
  void dispose() {
    _note.dispose();
    _search.dispose();
    super.dispose();
  }

  void _setAmount(int value) {
    setState(() => _amount = value);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showCupertinoDatePicker(
      context: context,
      initialDateTime: DateTime.fromMillisecondsSinceEpoch(_occurredAt),
      minimumDate: DateTime(now.year - 365 * 4),
      maximumDate: now.add(const Duration(days: 1)),
    );
    if (picked == null) return;
    // منتصف اليوم بتوقيت جهاز المستخدم ثم تحويله إلى فاصل UTC محفوظ.
    setState(() {
      _occurredAt = DateTime(picked.year, picked.month, picked.day, 12).millisecondsSinceEpoch;
    });
  }

  void _toggleSplit() {
    setState(() => _splits = !_splits);
    if (!_splits) _draftSplits = const [];
  }

  Future<void> _submit() async {
    if (_amount <= 0) {
      _snack('أدخل مبلغًا أكبر من صفر');
      return;
    }
    final household = ref.read(householdSelectionProvider);
    if (household == null) {
      _snack('افتح البيت أولًا');
      return;
    }
    final store = ref.read(storeProvider);
    final categories =
        ref.watch(categoriesProvider(household)).valueOrNull ?? const <Category>[];
    if (_isExpense && !_splits && _categoryId == null) {
      _snack('اختر فئة العملية');
      return;
    }
    final splits = _splits
        ? [
            for (final split in _draftSplits)
              if (split.amountMinor > 0)
                Split(categoryId: split.categoryId, amountMinor: split.amountMinor),
          ]
        : const <Split>[];
    if (splits.isNotEmpty && splits.fold<int>(0, (s, x) => s + x.amountMinor) != _amount) {
      _snack('مجموع الفئات لازم يساوي المبلغ');
      return;
    }
    final now = DateTime.now();
    final entry = _isExpense
        ? expenseEntry(
            householdId: household,
            userId: ref.read(appUserProvider).valueOrNull?.userId ?? 'local',
            amountMinor: _amount,
            paymentSource: _pocket ? PaymentSource.pocket : PaymentSource.house,
            categoryId: _splits ? null : _categoryId,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            splits: splits,
            occurredAtMs: _occurredAt,
            exceptional: _exceptional,
            important: _important,
          )
        : depositEntry(
            householdId: household,
            userId: ref.read(appUserProvider).valueOrNull?.userId ?? 'local',
            amountMinor: _amount,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            occurredAtMs: _occurredAt,
            important: _important,
          );
    final guard = await buildEntryGuarded(entry);
    await store.upsertEntries([guard]);
    await store.enqueueOutbox([outboxForEntry(guard)]);
    final undoId = UuidV7.next();
    await store.upsertPendingUndo(PendingUndo(
      id: undoId,
      entryId: guard.id,
      payload: jsonEncode({
        ...guard.toJson(),
        'op': OutboxOp.entryUpsert,
      }),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 10000,
    ));
    ref.read(syncEngineProvider).syncNow();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم الحفظ — يمكنك التراجع خلال ١٠ ثوانٍ'),
        duration: Duration(seconds: 3),
      ),
    );
    Navigator.of(context).pop();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final categories = household == null
        ? const <Category>[]
        : ref.watch(categoriesProvider(household)).valueOrNull ?? const <Category>[];

    return Scaffold(
      appBar: AppBar(title: Text(_isExpense ? 'إضافة مصروف' : 'إضافة إيداع')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _ModeToggle(
              isExpense: _isExpense,
              onChanged: (value) => setState(() => _isExpense = value),
            ),
            const SizedBox(height: 16),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('المبلغ', style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65))),
                        const SizedBox(height: 2),
                        Text(
                          _amount == 0 ? '٠' : formatMinor(_amount),
                          style: AppText.display(size: 30),
                        ),
                      ],
                    ),
                  ),
                  TextAction(
                    label: 'تاريخ',
                    onPressed: _pickDate,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_isExpense) ...[
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: 'من الخزينة',
                      selected: !_pocket,
                      onSelected: (_) => setState(() => _pocket = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: 'من جيبي',
                      selected: _pocket,
                      onSelected: (_) => setState(() => _pocket = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: 'مقسّم',
                      selected: _splits,
                      onSelected: (_) => _toggleSplit(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: 'استثنائي',
                      selected: _exceptional,
                      onSelected: (_) => setState(() => _exceptional = !_exceptional),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: 'مهم',
                      selected: _important,
                      onSelected: (_) => setState(() => _important = !_important),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('الفئة', style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65))),
              const SizedBox(height: 8),
              if (_splits)
                Column(
                  children: [
                    for (final category in categories)
                      SplitRow(
                        category: category,
                        amount: _splitAmounts[category.id] ?? 0,
                        onChanged: (value) {
                          setState(() {
                            _splitAmounts[category.id] = value;
                            _draftSplits = [
                              for (final c in categories)
                                if ((_splitAmounts[c.id] ?? 0) > 0)
                                  Split(categoryId: c.id, amountMinor: _splitAmounts[c.id]!),
                            ];
                          });
                        },
                      ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in categories)
                      ChoiceChip(
                        label: category.name,
                        icon: AppIcon(kind: glyphForKey(category.iconKey).kind, size: 16),
                        selected: _categoryId == category.id,
                        onSelected: (_) => setState(() => _categoryId = category.id),
                      ),
                  ],
                ),
            ],
            const SizedBox(height: 16),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: TextField(
                controller: _note,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'ملاحظة (اختياري) — مثلًا: فاتورة الإيجار',
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_amount > 1000000)
              SurfaceCard(
                color: AppColors.tomato.withOpacity(0.14),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'المبلغ كبير — تأكّد قبل الحفظ.',
                    style: AppText.roman(size: 14, color: AppColors.tomato),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            NumericKeypad(
              obscure: false,
              onDigit: (digits) => _setAmount(int.tryParse(digits) ?? 0),
              onBackspace: () => _setAmount(_amount <= 0 ? 0 : _amount ~/ 10),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: _isExpense ? 'احفظ المصروف' : 'احفظ الإيداع',
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            Text(
              'يُحفظ فورًا على جهازك، ويُرسَل لاحقًا إن كان اتصالك متقطعًا.',
              textAlign: TextAlign.center,
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.55)),
            ),
          ],
        ),
      ),
    );
  }

}

class ChoiceChip extends StatelessWidget {
  const ChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    this.icon,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final Widget? icon;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? AppColors.terracotta : theme.colorScheme.onSurface.withOpacity(0.7);
    return Material(
      color: selected ? AppColors.terracotta.withOpacity(0.14) : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        side: BorderSide(
          color: selected ? AppColors.terracotta : theme.dividerColor.withOpacity(0.5),
        ),
      ),
      child: InkWell(
        onTap: () => onSelected(!selected),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                icon!,
                const SizedBox(width: 6),
              ],
              Text(label, style: AppText.body(size: 13, color: color, weight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class SplitRow extends StatelessWidget {
  const SplitRow({
    super.key,
    required this.category,
    required this.amount,
    required this.onChanged,
  });

  final Category category;
  final int amount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          AppIcon(kind: glyphForKey(category.iconKey).kind, size: 18, color: AppColors.terracotta),
          const SizedBox(width: 10),
          Expanded(child: Text(category.name, style: AppText.body(size: 14, weight: FontWeight.w600))),
          Text(
            formatMinor(amount),
            style: AppText.amount(size: 16, color: theme.colorScheme.onSurface),
          ),
          TextAction(
            label: 'تخصيص',
            onPressed: () => onChanged(amount == 0 ? 100 : amount + 100),
          ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.isExpense, required this.onChanged});

  final bool isExpense;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(true),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isExpense ? AppColors.terracotta : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: Text(
                  'مصروف',
                  style: AppText.body(
                    size: 13,
                    color: isExpense ? Colors.white : theme.colorScheme.onSurface.withOpacity(0.7),
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !isExpense ? AppColors.olive : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: Text(
                  'إيداع',
                  style: AppText.body(
                    size: 13,
                    color: !isExpense ? Colors.white : theme.colorScheme.onSurface.withOpacity(0.7),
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

enum FeedFilter { all, deposits, expenses, settlements, goals, reversals }

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key, this.initialEntryId});

  final String? initialEntryId;

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _search = TextEditingController();
  FeedFilter _filter = FeedFilter.all;
  MonthWindow _window = monthWindowFor(DateTime.now().millisecondsSinceEpoch);
  bool _showReversals = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialEntryId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openEntry(widget.initialEntryId!);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<LedgerEntry> _apply(List<LedgerEntry> all) {
    final term = _search.text.trim();
    return all.where((entry) {
      if (!_showReversals && entry.type == EntryType.reversal) return false;
      if (entry.occurredAtMs < _window.startUtcMs || entry.occurredAtMs >= _window.endUtcMs) {
        return false;
      }
      switch (_filter) {
        case FeedFilter.all:
          return true;
        case FeedFilter.deposits:
          return entry.type == EntryType.deposit;
        case FeedFilter.expenses:
          return entry.type == EntryType.expense;
        case FeedFilter.settlements:
          return entry.type == EntryType.settlement;
        case FeedFilter.goals:
          return entry.type == EntryType.goalDeposit ||
              entry.type == EntryType.goalWithdrawal;
        case FeedFilter.reversals:
          return entry.type == EntryType.reversal;
      }
    }).where((entry) {
      if (term.isEmpty) return true;
      return (entry.note ?? '').contains(term) ||
          (entry.categoryId ?? '').contains(term);
    }).toList()
      ..sort((a, b) => b.occurredAtMs.compareTo(a.occurredAtMs));
  }

  void _openEntry(String id) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionDetailSheet(entryId: id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final visible = _apply(entries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('السجل'),
        actions: [
          IconButton(
            onPressed: () => setState(() => _showReversals = !_showReversals),
            icon: Icon(Icons.undo_outlined, color: _showReversals ? AppColors.terracotta : null),
            tooltip: 'إظهار التراجعات',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: 'ابحث في الملاحظات والفئات',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final filter in FeedFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: _filterLabel(filter),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? EmptyState(
                      title: 'لا عمليات في هذا الشهر',
                      message: 'جرّب تغيير الشهر أو الفلتر، أو أضف عملية جديدة.',
                      actionLabel: 'أضف عملية',
                      onAction: () => context.go('/add'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final entry = visible[index];
                        return ListRow(
                          title: _entryTitle(entry),
                          subtitle: _entrySubtitle(entry),
                          trailing: AmountText(
                            minor: entry.amountMinor,
                            size: 16,
                            useArabicDigits: ref.watch(displaySettingsProvider).useArabicDigits,
                          ),
                          icon: AppIcon(kind: glyphForKey(entry.categoryId ?? 'other').kind, size: 20),
                          onTap: () => _openEntry(entry.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _filterLabel(FeedFilter filter) {
    switch (filter) {
      case FeedFilter.all:
        return 'الكل';
      case FeedFilter.deposits:
        return 'إيداع';
      case FeedFilter.expenses:
        return 'مصروف';
      case FeedFilter.settlements:
        return 'تسوية';
      case FeedFilter.goals:
        return 'أهداف';
      case FeedFilter.reversals:
        return 'تراجع';
    }
  }
}

class TransactionDetailSheet extends ConsumerWidget {
  const TransactionDetailSheet({super.key, required this.entryId});

  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final store = ref.watch(storeProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final entry = _findEntry(entries, entryId);
    if (entry == null) {
      return const SizedBox.shrink();
    }
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ListView(
          controller: scrollController,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                AppIcon(kind: glyphForKey(entry.categoryId ?? 'other').kind, size: 28, color: AppColors.terracotta),
                const SizedBox(width: 12),
                Expanded(child: Text(_entryTitle(entry), style: AppText.display(size: 20))),
                AmountText(
                  minor: entry.amountMinor,
                  size: 20,
                  useArabicDigits: ref.watch(displaySettingsProvider).useArabicDigits,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${formatCairoDate(entry.occurredAtMs)} · ${formatCairoTime(entry.occurredAtMs)}',
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65)),
            ),
            const SizedBox(height: 16),
            if (entry.note != null && entry.note!.isNotEmpty)
              SurfaceCard(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(entry.note!, style: AppText.roman(size: 14)),
                ),
              ),
            if (entry.paymentSource == PaymentSource.pocket)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: SliverBanner(
                  message: 'أُدفع من الجيب، وأغالبه البيت يظهر في صفحة «سدّد لـ…».',
                  tone: BannerTone.partnerTwo,
                ),
              ),
            if (entry.exceptional || entry.important) ...[
              Wrap(
                spacing: 8,
                children: [
                  if (entry.exceptional) const Chip(label: 'استثنائي', color: AppColors.honey),
                  if (entry.important) const Chip(label: 'مهم', color: AppColors.terracotta),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Text('التعليقات', style: AppText.display(size: 18)),
            const SizedBox(height: 8),
            StreamBuilder<List<Comment>>(
              stream: household == null
                  ? const Stream<List<Comment>>.empty()
                  : store.watchComments(entryId),
              builder: (context, snapshot) {
                final comments = snapshot.data ?? const <Comment>[];
                if (comments.isEmpty) {
                  return Text(
                    'لا تعليقات بعد',
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                  );
                }
                return Column(
                  children: [
                    for (final comment in comments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SurfaceCard(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(comment.body, style: AppText.roman(size: 14)),
                                const SizedBox(height: 6),
                                Text(
                                  _formatAuthor(comment.authorId),
                                  style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.55)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: 'اكتب ردًا…',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SoftButton(
                    label: 'رد',
                    color: AppColors.teal,
                    onPressed: () {},
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SoftButton(
                    label: 'تعديل',
                    color: AppColors.terracotta,
                    onPressed: () => _edit(context, ref, entry),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SoftButton(
                    label: 'تراجع',
                    color: AppColors.tomato,
                    onPressed: () => _reverse(context, ref, entry),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static LedgerEntry? _findEntry(List<LedgerEntry> entries, String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  String _formatAuthor(String userId) => userId.isEmpty ? 'عضو' : 'الطرف الأول';

  Future<void> _edit(BuildContext context, WidgetRef ref, LedgerEntry entry) async {
    if (entry.type != EntryType.expense) return;
    final controller = TextEditingController(text: '${entry.amountMinor}');
    final noteController = TextEditingController(text: entry.note ?? '');
    final category = ref.read(categoriesProvider(entry.householdId)).valueOrNull ?? const <Category>[];
    final categoryId = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعديل المصروف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: controller, keyboard: TextInputType.number),
            const SizedBox(height: 12),
            TextField(controller: noteController, decoration: const InputDecoration(hintText: 'ملاحظة')),
            const SizedBox(height: 12),
            DropdownButton<String>(
              value: entry.categoryId,
              items: [
                for (final item in category)
                  DropdownMenuItem(value: item.id, child: Text(item.name)),
              ],
              onChanged: (_) {},
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, entry.categoryId),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (categoryId == null) return;
    final amount = int.tryParse(controller.text);
    if (amount == null || amount <= 0 || amount == entry.amountMinor) return;
    final store = ref.read(storeProvider);
    final [reversal, replacement] = editEntries(
      entry,
      amountMinor: amount,
      note: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
      categoryId: categoryId,
    );
    await store.upsertEntries([reversal, replacement]);
    await store.enqueueOutbox([
      outboxForEntry(reversal),
      outboxForEntry(replacement),
    ]);
    ref.read(syncEngineProvider).syncNow();
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _reverse(BuildContext context, WidgetRef ref, LedgerEntry entry) async {
    final store = ref.read(storeProvider);
    final reversal = reversalOf(entry);
    await store.upsertEntries([reversal]);
    await store.enqueueOutbox([outboxForEntry(reversal)]);
    ref.read(syncEngineProvider).syncNow();
    if (context.mounted) Navigator.pop(context);
  }
}
