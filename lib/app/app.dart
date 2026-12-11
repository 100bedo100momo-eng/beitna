/// جذر التطبيق: الثيم، المقياس، تجاهل الحركات المخفّضة، وقفل الواجهة.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../services/deep_links.dart';
import '../services/auth_controller.dart';
import '../services/lock_controller.dart';
import '../ui/design_system/theme.dart';
import '../ui/design_system/tokens.dart';
import '../ui/design_system/typography.dart';
import 'providers.dart';
import 'router.dart';

class BaytnaApp extends ConsumerWidget {
  const BaytnaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(displaySettingsProvider);
    final lock = ref.watch(lockControllerProvider);
    final router = ref.watch(appRouterProvider);

    final brightness = switch (settings.themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      _ => MediaQuery.platformBrightnessOf(context),
    };
    final theme = AppTheme.forSettings(settings, brightness);

    return MaterialApp.router(
      title: 'بيتنا',
      debugShowCheckedModeBanner: false,
      theme: theme,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scale = media.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 2.0);
        return MediaQuery(
          data: media.copyWith(
            textScaler: scale,
            disableAnimations: settings.reduceMotion || media.disableAnimations,
          ),
          child: DeepLinkBridge(
            child: _LockOverlay(
              locked: lock,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

/// يستمع إلى روابط `baytna://` ويستورد الجلسة عند عودة تأكيد البريد
/// أو إعادة تعيين كلمة السر.
class DeepLinkBridge extends ConsumerStatefulWidget {
  const DeepLinkBridge({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DeepLinkBridge> createState() => _DeepLinkBridgeState();
}

class _DeepLinkBridgeState extends ConsumerState<DeepLinkBridge> {
  DeepLinkService get _links => DeepLinkService.instance;

  @override
  void initState() {
    super.initState();
    _links.start();
    _subscribe();
  }

  void _subscribe() {
    _links.stream.listen((uri) async {
      if (uri.scheme != 'baytna') return;
      final backend = ref.read(backendProvider);
      final handled = await backend.importSessionFromCallbackUrl(uri);
      if (!mounted) return;
      if (handled) {
        ref.invalidate(authStateProvider);
        ref.read(householdSelectionProvider.notifier).select(null);
      }
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LockOverlay extends StatelessWidget {
  const _LockOverlay({required this.locked, required this.child});

  final bool locked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    return const _LockScreen();
  }
}

class _LockScreen extends ConsumerWidget {
  const _LockScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(lockControllerProvider.notifier);
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_outline, size: 38),
                ),
                const SizedBox(height: 24),
                Text('بيتنا مقفلة', textAlign: TextAlign.center, style: AppText.display(size: 26)),
                const SizedBox(height: 8),
                Text(
                  'أدخل رقم القفل لمواصلة الدفتر.',
                  textAlign: TextAlign.center,
                  style: AppText.roman(size: 14, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)),
                ),
                const SizedBox(height: 28),
                _PincodePad(onSubmitted: (pin) => _submit(context, controller, pin)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit(BuildContext context, LockController controller, String pin) async {
    final ok = await controller.verifyPin(pin);
    if (!ok) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم غير صحيح، حاول مرة أخرى')),
      );
      return;
    }
    controller.unlock();
  }
}

class _PincodePad extends StatefulWidget {
  const _PincodePad({required this.onSubmitted});

  final ValueChanged<String> onSubmitted;

  @override
  State<_PincodePad> createState() => _PincodePadState();
}

class _PincodePadState extends State<_PincodePad> {
  final StringBuffer _buffer = StringBuffer();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          _buffer.isEmpty ? '' : '•' * _buffer.length,
          style: AppText.display(size: 30, color: Theme.of(context).colorScheme.onSurface),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var digit = 1; digit <= 9; digit++)
              _KeyButton(
                label: '$digit',
                onTap: () {
                  setState(() => _buffer.write('$digit'));
                },
              ),
            _KeyButton(
              label: '',
              icon: Icons.backspace_outlined,
              onTap: () {
                setState(() => _buffer.clear());
              },
            ),
            _KeyButton(label: '0', onTap: () => setState(() => _buffer.write('0'))),
            _KeyButton(
              label: '',
              icon: Icons.check,
              onTap: () {
                if (_buffer.length == 6) widget.onSubmitted(_buffer.toString());
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, this.icon, required this.onTap});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 62,
      height: 62,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.6)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: icon == null
                ? Text(label, style: AppText.display(size: 24))
                : Icon(icon, size: 24),
          ),
        ),
      ),
    );
  }
}
