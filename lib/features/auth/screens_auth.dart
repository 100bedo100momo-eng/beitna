/// شاشة البداية، الدخول/التسجيل، وشاشة إعدادات المشروع عند غياب المتغيرات.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../services/auth_controller.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/painters/heart_pulse.dart';

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(30),
              ),
              child: const HeartPulsePainter(progress: 1, ring: 0.35),
            ),
            const SizedBox(height: 24),
            Text('بيتنا', textAlign: TextAlign.center, style: AppText.display(size: 34)),
            const SizedBox(height: 6),
            Text('فلوسنا في بيت واحد', textAlign: TextAlign.center, style: AppText.roman(size: 16)),
            const SizedBox(height: 24),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('لم يضبط المشروع بعد', style: AppText.display(size: 18)),
                  const SizedBox(height: 10),
                  Text(
                    'هنزّع السيرفر وربطه بهذا الجهاز قبل الاستخدام:',
                    style: AppText.roman(size: 14),
                  ),
                  const SizedBox(height: 12),
                  _CodeLine('flutter run --dart-define=SUPABASE_URL=https://…'),
                  _CodeLine('flutter run --dart-define=SUPABASE_ANON_KEY=eyJ…'),
                  const SizedBox(height: 12),
                  Text(
                    'في بيئة الإصدار يُضبَط السيرفر عبر GitHub Secrets، ولا يُكتب أي سر داخل التطبيق.',
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: AppText.label()),
    );
  }
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(36),
                    ),
                    child: const HeartPulsePainter(progress: 1),
                  ),
                  const SizedBox(height: 28),
                  Text('بيتنا', textAlign: TextAlign.center, style: AppText.display(size: 38)),
                  const SizedBox(height: 4),
                  Text(
                    'فلوسنا في بيت واحد',
                    textAlign: TextAlign.center,
                    style: AppText.roman(size: 16, color: theme.colorScheme.onSurface.withOpacity(0.75)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'دفتر حسابات البيت المشترك، يعمل أوفلاين أولًا ويتحدّث مع زوجه عند الاتصال.',
                    textAlign: TextAlign.center,
                    style: AppText.roman(size: 14, color: theme.colorScheme.onSurface.withOpacity(0.65)),
                  ),
                  const SizedBox(height: 32),
                  PrimaryButton(
                    label: 'ادخل إلى بيتنا',
                    icon: Icons.login_outlined,
                    onPressed: () => context.go('/auth'),
                  ),
                  const SizedBox(height: 12),
                  SoftButton(
                    label: 'أنشئ حساب جديد',
                    icon: Icons.person_add_alt_1_outlined,
                    color: AppColors.teal,
                    onPressed: () => context.go('/auth?mode=signup'),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'بريد إلكتروني وكلمة سر من ثمانية أحرف على الأقل. كل شخص حسابه الخاص.',
                    textAlign: TextAlign.center,
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.55)),
                  ),
                  if (auth.notice != null) ...[
                    const SizedBox(height: 16),
                    SurfaceCard(
                      color: AppColors.olive.withOpacity(0.16),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          auth.notice!,
                          style: AppText.roman(size: 14, color: AppColors.olive),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(authControllerProvider.notifier);
    final state = ref.watch(authControllerProvider);
    final mode = ref.watch(authModeProvider);
    final signupRequested = ModalRoute.of(context)?.settings.arguments as bool? ?? false;

    if (signupRequested && mode == AuthMode.signIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(authModeProvider.notifier).set(AuthMode.signUp);
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(mode == AuthMode.signUp ? 'أنشئ حسابك' : 'ادخل إلى بيتنا')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              mode == AuthMode.signUp
                  ? 'حسابك الخاص، على موبايلك.'
                  : 'ادخل ليواصل الدفتر من حيث توقفته.',
              style: AppText.roman(size: 15, color: theme.colorScheme.onSurface.withOpacity(0.75)),
            ),
            const SizedBox(height: 24),
            Field(
              label: 'البريد الإلكتروني',
              controller: _email,
              keyboard: TextInputType.emailAddress,
              hint: 'name@example.com',
            ),
            const SizedBox(height: 16),
            Field(
              label: 'كلمة المرور',
              controller: _password,
              keyboard: TextInputType.visiblePassword,
              obscure: _obscure,
            ),
            Row(
              children: [
                if (mode == AuthMode.signIn)
                  TextAction(
                    label: 'نسيت كلمة السر؟',
                    onPressed: () => controller.resetPassword(_email.text),
                  ),
                const Spacer(),
                if (mode == AuthMode.signUp)
                  Text(
                    'سيُرسَل رابط التأكيد',
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (state.error != null) ...[
              SurfaceCard(
                color: AppColors.tomato.withOpacity(0.14),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(state.error!, style: AppText.roman(size: 14, color: AppColors.tomato)),
                ),
              ),
              const SizedBox(height: 16),
            ],
            PrimaryButton(
              label: mode == AuthMode.signUp ? 'أنشئ الحساب' : 'ادخل',
              busy: state.busy,
              onPressed: () => controller.submit(_email.text, _password.text),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => ref.read(authModeProvider.notifier).set(
                    mode == AuthMode.signUp ? AuthMode.signIn : AuthMode.signUp,
                  ),
              child: Text(
                mode == AuthMode.signUp ? 'لدي حساب — ادخل' : 'ليس لديك حساب؟ أنشئ واحد',
                style: AppText.body(size: 14, color: AppColors.terracotta, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'البيانات محفوظة على جهازك أولًا؛ السيرفر هو نسخةك الاحتياطية عند الاتصال.',
              textAlign: TextAlign.center,
              style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.5)),
            ),
          ],
        ),
      ),
    );
  }
}
