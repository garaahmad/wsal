import '../../shared/models/user_role.dart';

/// Centralized GoRouter path and name constants for AccessBridge.
abstract final class RouteNames {
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String login = '/auth/login';
  static const String register = '/auth/register';

  // Role-specific dashboards
  static const String dashboardPrefix = '/dashboard';
  static const String superAdminDashboard = '/dashboard/super-admin';
  static const String shelterManagerDashboard = '/dashboard/shelter-manager';
  static const String organizationManagerDashboard =
      '/dashboard/organization-manager';
  static const String fieldWorkerDashboard = '/dashboard/field-worker';
  static const String beneficiaryDashboard = '/dashboard/beneficiary';

  // Shared authenticated destinations
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String settings = '/settings';
  static const String accessDenied = '/access-denied';

  // Feature destinations (Agent 2 integration)
  static const String beneficiaryRegistration = '/register-beneficiary';
  static const String needs = '/needs';
  static const String registerNeed = '/needs/new';
  static const String serviceRequests = '/service-requests';
  static const String createServiceRequest = '/service-requests/new';
  static const String aidHistory = '/aid-history';
  static const String complaints = '/complaints';
  static const String opportunities = '/opportunities';
  static const String pdfExport = '/pdf-export';
  static const String beneficiaryQr = '/qr/my-code';
  static const String qrScanner = '/qr/scan';
  static const String serviceMap = '/map';

  static String dashboardForRole(UserRole role) => role.dashboardPath;

  static const Set<String> authRoutes = <String>{login, register};

  static const Set<String> sharedAuthenticatedRoutes = <String>{
    profile,
    notifications,
    settings,
    accessDenied,
  };

  /// Feature route prefixes accessible to authenticated roles (subject to
  /// role-specific checks such as `/qr/scan`).
  static const List<String> featureRoutePrefixes = <String>[
    beneficiaryRegistration,
    needs,
    serviceRequests,
    aidHistory,
    complaints,
    opportunities,
    pdfExport,
    beneficiaryQr,
    qrScanner,
    serviceMap,
  ];

  static bool isFeatureRoute(String path) {
    for (final prefix in featureRoutePrefixes) {
      if (path == prefix || path.startsWith('$prefix/')) {
        return true;
      }
    }
    return false;
  }
}
