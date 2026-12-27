import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/providers/auth_controller.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/dashboard/presentation/screens/access_denied_screen.dart';
import '../../features/dashboard/presentation/screens/beneficiary_dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/field_worker_dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/organization_manager_dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/shelter_manager_dashboard_screen.dart';
import '../../features/dashboard/presentation/screens/super_admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/widgets/dashboard_shell.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/onboarding/presentation/providers/onboarding_provider.dart';
import '../../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/settings_screen.dart';
import '../../smart_features/smart_features_app.dart';
import '../../smart_features/smart_features_routes.dart';
import '../localization/app_localizations.dart';
import '../widgets/app_error_state.dart';
import 'role_guard.dart';
import 'route_names.dart';

/// Listenable bridge notifying GoRouter when auth or onboarding state changes.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (_, _) {
      notifyListeners();
    });
    ref.listen<bool>(onboardingCompletedProvider, (_, _) {
      notifyListeners();
    });
  }
}

/// Application GoRouter configuration with auth & role-aware route guards.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);

  final router = GoRouter(
    initialLocation: RouteNames.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final onboardingCompleted = ref.read(onboardingCompletedProvider);

      return RoleGuard.evaluateRedirect(
        location: state.uri.toString(),
        authStatus: authState.status,
        userRole: authState.role,
        onboardingCompleted: onboardingCompleted,
      );
    },
    routes: <RouteBase>[
      GoRoute(
        path: RouteNames.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RouteNames.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RouteNames.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: RouteNames.accessDenied,
        builder: (context, state) => const AccessDeniedScreen(),
      ),
      GoRoute(
        path: RouteNames.smartHub,
        builder: (context, state) => const SmartFeaturesHubScreen(),
      ),
      ...SmartFeaturesRouter.buildFeatureRoutes(),
      ShellRoute(
        builder: (context, state, child) {
          return DashboardShell(
            location: state.uri.path,
            child: child,
          );
        },
        routes: <RouteBase>[
          GoRoute(
            path: RouteNames.superAdminDashboard,
            builder: (context, state) => const SuperAdminDashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.shelterManagerDashboard,
            builder: (context, state) => const ShelterManagerDashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.organizationManagerDashboard,
            builder: (context, state) =>
                const OrganizationManagerDashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.fieldWorkerDashboard,
            builder: (context, state) => const FieldWorkerDashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.beneficiaryDashboard,
            builder: (context, state) => const BeneficiaryDashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.notifications,
            builder: (context, state) => const NotificationsScreen(),
          ),
          GoRoute(
            path: RouteNames.profile,
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: RouteNames.settings,
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) {
      final l10n = context.l10n;
      final role = ref.read(authControllerProvider).role;
      return Scaffold(
        body: AppErrorState(
          message: state.error?.toString() ?? l10n.somethingWentWrong,
          retryLabel: role != null ? l10n.returnToDashboard : l10n.signIn,
          onRetry: () => context.go(
            role != null ? RouteNames.dashboardForRole(role) : RouteNames.login,
          ),
        ),
      );
    },
  );

  ref.onDispose(() {
    refreshNotifier.dispose();
    router.dispose();
  });

  return router;
});
