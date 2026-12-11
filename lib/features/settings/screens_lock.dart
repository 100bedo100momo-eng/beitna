/// شاشة القفل عندما يكون التطبيق في الخلفية وقت طويل.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../services/lock_controller.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/design_system/tokens.dart';

class LockScreenRoute extends ConsumerStatefulWidget {
  const LockScreenRoute({super.key});

  @override
  ConsumerState<LockScreenRoute> createState() => _LockScreenRouteState();
}

class _LockScreenRouteState extends ConsumerState<LockScreenRoute> {
  final StringBuffer _buffer = StringBuffer();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(lockControllerProvider.notifier);
    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_outline, size: 38),
                  ),
                  const SizedBox(height: 24),
                  Text('بيتنا مقفلة', textAlign: TextAlign.center, style: AppText.display(size: 26)),
                  const SizedBox(height: 8),
                  Text(
                    'أدخل رقم القفل من ستة أرقام',
                    textAlign: TextAlign.center,
                    style: AppText.roman(size: 14, color: theme.colorScheme.onSurface.withOpacity(0.7)),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _buffer.isEmpty ? '· · · · · ·' : '•' * _buffer.length,
                    textAlign: TextAlign.center,
                    style: AppText.display(size: 28),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final digit in ['1', '2', '3'])
                        _Key('$digit', () => _buffer.write('$digit')),
                      for (final digit in ['4', '5', '6'])
                        _Key('$digit', () => _buffer.write('$digit')),
                      for (final digit in ['7', '8', '9'])
                        _Key('$digit', () => _buffer.write('$digit')),
                      _Key('', () => _buffer.clear(), icon: Icons.backspace_outlined),
                      _Key('0', () => _buffer.write('0')),
                      _Key(
                        '',
                        () => _submit(controller),
                        icon: Icons.arrow_forward,
                        filled: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit(LockController controller) async {
    if (_buffer.length != 6) return;
    final ok = await controller.verifyPin(_buffer.toString());
    if (!mounted) return;
    if (!ok) {
      setState(_buffer.clear);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم غير صحيح')),
      );
      return;
    }
    await controller.unlock();
    if (!mounted) return;
    context.go('/');
  }
}

class _Key extends StatelessWidget {
  const _Key(this.label, this.onTap, {this.icon, this.filled = false});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 62,
      height: 62,
      child: Material(
        color: filled ? AppColors.terracotta : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          side: BorderSide(color: theme.dividerColor.withOpacity(0.5)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: icon == null
                ? Text(label, style: AppText.display(size: 24, color: filled ? Colors.white : null))
                : Icon(icon, size: 24, color: filled ? Colors.white : null),
          ),
        ),
      ),
    );
  }
}
