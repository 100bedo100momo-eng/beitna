/// الأونبوردينغ: الاسم الظاهر، شخصية مرسومة من ثمانية أشكال، وإشعارات.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/ids/uuid_v7.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/painters/avatar_painter.dart';
import '../../ui/design_system/tokens.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  int _character = 0;

  static const List<Color> _colors = [
    AppColors.terracotta,
    AppColors.teal,
    AppColors.rose,
    AppColors.olive,
    AppColors.honey,
    AppColors.teal,
    AppColors.terracotta,
    AppColors.olive,
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('عوّدنا عليّ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('كم تريد أن يظهر لك اسم في الدفتر؟', style: AppText.display(size: 20)),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'مثال: أحمد',
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text('اختر شخصية تظهر بجانب اسمك', style: AppText.display(size: 18)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < _colors.length; i++)
                  _CharacterTile(
                    selected: _character == i,
                    color: _colors[i],
                    label: 'شخصية ${i + 1}',
                    onTap: () => setState(() => _character = i),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            SurfaceCard(
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.olive.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: const Icon(Icons.notifications_outlined, color: AppColors.olive),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('التذكيرات', style: AppText.body(size: 15, weight: FontWeight.w600)),
                        Text(
                          'تنبيه قبل فاتورة المستحقة، ولوحة الميزانية عند ٨٠٪.',
                          style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: true,
                    onChanged: (_) {},
                    activeColor: AppColors.olive,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            PrimaryButton(
              label: 'دخل إلى البيت',
              onPressed: () async {
                final name = _name.text.trim();
                if (name.isEmpty) {
                  setState(() {});
                  return;
                }
                final store = ref.read(storeProvider);
                final user = ref.read(appUserProvider).valueOrNull;
                await store.setMeta('onboarding.complete', '1');
                // Local-only mode: there is no remote account, so the local user is
                // created here. Without this record the router sends the user back to
                // onboarding forever.
                await store.setMeta(
                  'auth.user',
                  const JsonEncoder().convert({
                    'user_id': user?.userId ?? UuidV7.next(),
                    'email': user?.email ?? '',
                    'display_name': name,
                    'character_key': 'member-${_character + 1}',
                    'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
                  }),
                );
                if (!context.mounted) return;
                context.go('/');
              },
            ),
            const SizedBox(height: 16),
            Text(
              'يمكنك تغيير الاسم والشخصية لاحقًا من الإعدادات.',
              textAlign: TextAlign.center,
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.55)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharacterTile extends StatelessWidget {
  const _CharacterTile({
    required this.selected,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 92,
      child: Material(
        color: selected ? color.withOpacity(0.14) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: BorderSide(
            color: selected ? color : theme.dividerColor.withOpacity(0.5),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.16),
                    shape: BoxShape.circle,
                  ),
                  child: CustomPaint(
                    painter: AvatarPainter(
                      leftColor: color,
                      rightColor: color.withOpacity(0.6),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  selected ? 'مُختار' : label.split(' ').last,
                  style: AppText.label(
                    color: selected ? color : theme.colorScheme.onSurface.withOpacity(0.6),
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
