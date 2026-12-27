import '../../features/auth/presentation/providers/auth_controller.dart';
import '../../features/shared/extensions/user_role_permissions.dart';
import '../../shared/models/user_role.dart';
import 'route_names.dart';

/// Pure navigation & role access guard used by GoRouter.
///
/// SECURITY NOTE:
/// Frontend route guards improve UX and prevent accidental navigation to
/// mismatched role screens. They are NEVER a substitute for backend RBAC.
/// Every protected backend endpoint must independently verify the JWT and role.
abstract final class RoleGuard {
  /// Returns `true` if [userRole] is permitted to open [location].
  static bool canAccessPath({
    required String location,
    required UserRole userRole,
  }) {
    final path = _stripQuery(location);

    if (RouteNames.sharedAuthenticatedRoutes.contains(path)) {
      return true;
    }

    if (path == RouteNames.qrScanner) {
      return userRole.canScanBeneficiaryQr;
    }

    if (RouteNames.isFeatureRoute(path)) {
      return true;
    }

    if (path.startsWith('${RouteNames.dashboardPrefix}/')) {
      final targetRole = UserRole.fromDashboardPath(path);
      return targetRole != null && targetRole == userRole;
    }

    return false;
  }

  /// Evaluates app-wide auth, onboarding, and role redirect rules.
  static String? evaluateRedirect({
    required String location,
    required AuthStatus authStatus,
    required UserRole? userRole,
    required bool onboardingCompleted,
  }) {
    final path = _stripQuery(location);

    // 1. Wait on splash while bootstrapping persisted session.
    if (authStatus == AuthStatus.initial) {
      return path == RouteNames.splash ? null : RouteNames.splash;
    }

    // 2. Unauthenticated users.
    if (authStatus == AuthStatus.unauthenticated || userRole == null) {
      if (!onboardingCompleted) {
        return path == RouteNames.onboarding ? null : RouteNames.onboarding;
      }

      if (RouteNames.authRoutes.contains(path)) {
        return null;
      }

      return RouteNames.login;
    }

    // 3. Authenticated users.
    final homeDashboard = RouteNames.dashboardForRole(userRole);

    if (path == '/' ||
        path == RouteNames.splash ||
        path == RouteNames.onboarding ||
        RouteNames.authRoutes.contains(path)) {
      return homeDashboard;
    }

    if (RouteNames.sharedAuthenticatedRoutes.contains(path)) {
      return null;
    }

    if (path == RouteNames.qrScanner) {
      return userRole.canScanBeneficiaryQr ? null : RouteNames.accessDenied;
    }

    if (RouteNames.isFeatureRoute(path)) {
      return null;
    }

    if (path.startsWith('${RouteNames.dashboardPrefix}/')) {
      final targetRole = UserRole.fromDashboardPath(path);
      if (targetRole == null) {
        return homeDashboard;
      }
      if (targetRole != userRole) {
        return RouteNames.accessDenied;
      }
      return null;
    }

    return homeDashboard;
  }

  static String _stripQuery(String location) {
    final questionIndex = location.indexOf('?');
    return questionIndex == -1
        ? location
        : location.substring(0, questionIndex);
  }
}
