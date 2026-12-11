/// الإعدادات: الملف، الألوان، القفل، المظهر، الأرقام، الفئات، الحدود، النسخ، فك الارتباط، الخروج.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../data/sync/outbox_builder.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/icons/app_icons.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final user = ref.watch(appUserProvider).valueOrNull;
    final settings = ref.watch(displaySettingsProvider);
    final lock = ref.watch(lockControllerProvider);
    final store = ref.watch(storeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _ProfileCard(user: user, household: household),
            const SizedBox(height: 12),
            SectionLabel('المظهر'),
            SurfaceCard(
              child: Column(
                children: [
                  SwitchRow(
                    label: 'الوضع الداكن',
                    value: settings.themeMode == ThemeMode.dark,
                    onChanged: (value) => ref
                        .read(displaySettingsProvider.notifier)
                        .update(settings.copyWith(themeMode: value ? ThemeMode.dark : ThemeMode.light)),
                  ),
                  const Divider(),
                  SwitchRow(
                    label: 'الأرقام العربية',
                    value: settings.useArabicDigits,
                    onChanged: (value) => ref
                        .read(displaySettingsProvider.notifier)
                        .update(settings.copyWith(useArabicDigits: value)),
                  ),
                  const Divider(),
                  SwitchRow(
                    label: 'تقليل الحركات',
                    value: settings.reduceMotion,
                    onChanged: (value) => ref
                        .read(displaySettingsProvider.notifier)
                        .update(settings.copyWith(reduceMotion: value)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel('الأمان'),
            SurfaceCard(
              child: Column(
                children: [
                  SwitchRow(
                    label: 'قفل الفتح',
                    subtitle: 'رقم من ستة أرقام، وقفل تلقائي بعد دقيقة في الخلفية',
                    value: lock,
                    onChanged: (value) => value ? _setupPin(context, ref) : lock,
                  ),
                  const Divider(),
                  SwitchRow(
                    label: 'بصمة الإصبع',
                    value: false,
                    onChanged: (_) {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel('الفئات'),
            if (household == null)
              const ListRow(title: 'لا يوجد بيت', subtitle: 'افتح البيت أولًا')
            else
              CategoryManager(household: household),
            const SizedBox(height: 16),
            SectionLabel('الحدود والتنبيهات'),
            SurfaceCard(
              child: Column(
                children: [
                  NumberRow(
                    label: 'تنبيه «متأكد؟» للمبالغ الأكبر من',
                    value: ref.watch(largeAmountThresholdProvider),
                    suffix: 'جنيه',
                    onChanged: (value) => ref.read(largeAmountThresholdProvider.notifier).set(value * 100),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel('النسخ الاحتياطي'),
            SurfaceCard(
              child: Column(
                children: [
                  ListButton(
                    label: 'تصدير نسخة كاملة (JSON)',
                    icon: GlyphKind.download,
                    onTap: () => _exportJson(context, ref),
                  ),
                  const Divider(),
                  ListButton(
                    label: 'استيراد نسخة محفوظة',
                    icon: GlyphKind.upload,
                    onTap: () => _importJson(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel('البيت'),
            SurfaceCard(
              child: Column(
                children: [
                  ListButton(
                    label: 'تحميل نسختي قبل فك الارتباط',
                    icon: GlyphKind.download,
                    onTap: () => _downloadCopy(context, ref),
                  ),
                  const Divider(),
                  ListButton(
                    label: 'طلب فك الارتباط',
                    icon: GlyphKind.logout,
                    color: AppColors.tomato,
                    onTap: () => _confirmUnlink(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionLabel('الحساب'),
            SurfaceCard(
              child: Column(
                children: [
                  ListButton(
                    label: 'تسجيل الخروج',
                    icon: GlyphKind.logout,
                    color: AppColors.tomato,
                    onTap: () => _signOut(context, ref),
                  ),
                  const Divider(),
                  ListButton(
                    label: 'عن التطبيق',
                    icon: GlyphKind.receipt,
                    onTap: () => _about(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'بيتنا — إصدار 1.0.0 · العمل محليًا أولًا، السيرفر نسخة احتياطية.',
              textAlign: TextAlign.center,
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.45)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setupPin(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('اطلب قفل الفتح'),
        content: TextField(
          controller: controller,
          keyboard: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(hintText: 'ستة أرقام'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (pin == null || pin.length != 6) return;
    await ref.read(lockControllerProvider.notifier).setPin(pin);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تفعيل القفل')),
    );
  }

  Future<void> _exportJson(BuildContext context, WidgetRef ref) async {
    final store = ref.read(storeProvider);
    final household = ref.read(householdSelectionProvider);
    final payload = {
      'app': 'baytna',
      'version': 1,
      'exported_at_ms': DateTime.now().millisecondsSinceEpoch,
      'household_id': household,
      'entries': (await store.entries(household ?? '')).map((e) => e.toJson()).toList(),
      'bills': (await store.watchBills(household ?? '').first).map((b) => b.toJson()).toList(),
      'templates': (await store.watchTemplates(household ?? '').first).map((t) => t.toJson()).toList(),
      'goals': (await store.watchGoals(household ?? '').first).map((g) => g.toJson()).toList(),
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);
    await Clipboard.setData(ClipboardData(text: encoded));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تصدير النسخة إلى الحافظة')),
    );
  }

  Future<void> _importJson(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('استيراد نسخة'),
        content: TextField(
          controller: controller,
          maxLines: 6,
          decoration: const InputDecoration(hintText: 'الصق محتوى ملف التصدير'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('استيراد'),
          ),
        ],
      ),
    );
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final map = Map<String, Object?>.from(jsonDecode(raw) as Map);
      final entries = (map['entries'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LedgerEntry.fromJson(Map<String, Object?>.from(e)))
          .toList();
      await ref.read(storeProvider).upsertEntries(entries);
      ref.read(syncEngineProvider).syncNow();
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الملف غير صالح')),
      );
    }
  }

  Future<void> _downloadCopy(BuildContext context, WidgetRef ref) async {
    final store = ref.read(storeProvider);
    final household = ref.read(householdSelectionProvider);
    final payload = {
      'household_id': household,
      'exported_at_ms': DateTime.now().millisecondsSinceEpoch,
      'entries': (await store.entries(household ?? '')).map((e) => e.toJson()).toList(),
      'bills': (await store.watchBills(household ?? '').first).map((b) => b.toJson()).toList(),
      'templates': (await store.watchTemplates(household ?? '').first).map((t) => t.toJson()).toList(),
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);
    await Clipboard.setData(ClipboardData(text: encoded));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تحضير النسخة في الحافظة — احفظها خارج التطبيق')),
    );
  }

  Future<void> _confirmUnlink(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('فك الارتباط'),
        content: const Text(
          'بعد الفك البيت يبقى للقراءة ٩٠ يوم ثم يُحذف نهائيًا. '
          'الطرف الآخر يأخذ نسخته قبل ذلك.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('متابعة')),
        ],
      ),
    );
    if (confirmed != true) return;
    final household = ref.read(householdSelectionProvider);
    if (household == null) return;
    await ref.read(remoteProvider).requestUnlink(household);
    await ref.read(syncEngineProvider).syncNow();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم طلب الفك؛ ينتظر الطرف الآخر حتى ٧ أيام')),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(backendProvider).signOut();
    ref.read(householdSelectionProvider.notifier).select(null);
    ref.invalidate(appUserProvider);
    if (!context.mounted) return;
    context.go('/welcome');
  }

  void _about(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('عن بيتنا'),
        content: const Text(
          'دفتر الحسابات المشترك للزوجين. الأرقام محسوبة محليًا بالقروش، '
          'والمزامنة تعمل بالترتيب عند عودة الاتصال. لا يُرسل أي سر سيرفر إلى التطبيق.',
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسنًا'))],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user, required this.household});

  final AppUser? user;
  final String? household;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.teal.withOpacity(0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_outline, color: AppColors.teal),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user?.displayName ?? 'عضو البيت', style: AppText.body(size: 16, weight: FontWeight.w700)),
                Text(
                  user?.email ?? '',
                  style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65)),
                ),
                if (household != null)
                  Text(
                    'البيت: $household',
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.5)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        text,
        style: AppText.label(
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
          weight: FontWeight.w700,
        ),
      ),
    );
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.body(size: 15, weight: FontWeight.w600)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                  ),
                ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class NumberRow extends StatelessWidget {
  const NumberRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.suffix,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppText.body(size: 15, weight: FontWeight.w600))),
        SizedBox(
          width: 150,
          child: TextField(
            keyboardType: TextInputType.number,
            onChanged: (text) => onChanged(int.tryParse(text) ?? 0),
            decoration: InputDecoration(
              suffixText: suffix,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }
}

class ListButton extends StatelessWidget {
  const ListButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
  });

  final String label;
  final GlyphKind icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            AppIcon(kind: icon, size: 20, color: color ?? AppColors.terracotta),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: AppText.body(size: 15, weight: FontWeight.w600))),
            Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
          ],
        ),
      ),
    );
  }
}

class CategoryManager extends ConsumerWidget {
  const CategoryManager({super.key, required this.household});

  final String household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final categories = ref.watch(categoriesProvider(household)).valueOrNull ?? const <Category>[];
    return Column(
      children: [
        for (final category in categories.where((c) => !c.archived))
          ListRow(
            title: category.name,
            trailing: TextAction(
              label: 'أرشِف',
              color: AppColors.tomato,
              onPressed: () async {
                await store.upsertCategories([category.copyWith(archived: true)]);
                await store.enqueueOutbox([outboxForCategory(category.copyWith(archived: true))]);
                ref.read(syncEngineProvider).syncNow();
              },
            ),
            icon: AppIcon(kind: glyphForKey(category.iconKey).kind, size: 18),
          ),
      ],
    );
  }
}
