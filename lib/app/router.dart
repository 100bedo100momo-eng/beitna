/// تنقّل التطبيق المحلي: الإعداد الأول، القفل، والشاشات الأساسية.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../features/bills/screens_bills.dart';
import '../features/budgets/screens_budgets.dart';
import '../features/fund/screens_fund.dart';
import '../features/notifications/screens_notifications.dart';
import '../features/onboarding/screens_onboarding.dart';
import '../features/reports/screens_reports.dart';
import '../features/settings/screens_lock.dart';
import '../features/settings/screens_settings.dart';
import '../features/settlement/screens_settle.dart';
import '../services/lock_controller.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/lock', builder: (_, __) => const LockScreenRoute()),
      GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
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
      final user = ref.read(appUserProvider);
      if (user.isLoading) return null;
      final location = state.matchedLocation;
      if (user.valueOrNull == null) {
        return location == '/onboarding' ? null : '/onboarding';
      }
      final locked = ref.read(lockControllerProvider);
      if (locked && location != '/lock') return '/lock';
      return null;
    },
  );

  ref.listen(appUserProvider, (_, __) => router.refresh());
  ref.listen(lockControllerProvider, (_, __) => router.refresh());
  ref.onDispose(router.dispose);
  return router;
});
