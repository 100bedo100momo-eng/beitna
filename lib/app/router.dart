/// تنقّل التطبيق: جميع المسارات المحدّدة في المواصفة، مع إعادة توجيه
/// عامة تعتمد على الجلسة والقفل.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/config.dart';
import '../app/providers.dart';
import '../features/auth/screens_auth.dart';
import '../features/bills/screens_bills.dart';
import '../features/budgets/screens_budgets.dart';
import '../features/fund/screens_fund.dart';
import '../features/notifications/screens_notifications.dart';
import '../features/onboarding/screens_onboarding.dart';
import '../features/pairing/screens_pairing.dart';
import '../features/reports/screens_reports.dart';
import '../features/settlement/screens_settle.dart';
import '../features/settings/screens_lock.dart';
import '../features/settings/screens_settings.dart';
import '../services/auth_controller.dart';
import '../services/lock_controller.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/setup', builder: (_, __) => const SetupScreen()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/auth', builder: (_, __) => const AuthScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/pair', builder: (_, __) => const PairScreen()),
      GoRoute(path: '/lock', builder: (_, __) => const LockScreenRoute()),
      GoRoute(
        path: '/',
        builder: (_, __) => const HomeScreen(),
      ),
      GoRoute(
        path: '/add',
        builder: (context, state) => AddTransactionScreen(
          initialType: state.uri.queryParameters['type'] ?? 'expense',
        ),
      ),
      GoRoute(path: '/feed', builder: (_, __) => const FeedScreen()),
      GoRoute(
        path: '/feed/:entryId',
        builder: (_, state) => FeedScreen(initialEntryId: state.pathParameters['entryId']),
      ),
      GoRoute(path: '/bills', builder: (_, __) => const BillsScreen()),
      GoRoute(path: '/budgets', builder: (_, __) => const BudgetsScreen()),
      GoRoute(path: '/goals', builder: (_, __) => const GoalsScreen()),
      GoRoute(path: '/reports', builder: (_, __) => const ReportsScreen()),
      GoRoute(path: '/settle', builder: (_, __) => const SettlementScreen()),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/review', builder: (_, __) => const ReviewScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
    ],
    redirect: (context, state) {
      final configured = AppConfig.hasSupabase;
      final auth = ref.read(authStateProvider);
      final user = auth.valueOrNull;
      final locked = ref.read(lockControllerProvider);
      final location = state.matchedLocation;

      if (!configured) return '/setup';
      if (auth.isLoading && user == null) return null;
      if (user == null) {
        if (location == '/welcome' || location == '/auth') return location;
        return '/welcome';
      }
      if (locked && location != '/lock') return '/lock';
      return null;
    },
  );

  ref.onDispose(router.dispose);
  return router;
});
