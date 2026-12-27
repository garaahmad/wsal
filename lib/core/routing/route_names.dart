import '../../shared/models/user_role.dart';
import '../../smart_features/smart_features_routes.dart';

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

  // Smart mobile & offline-first module destinations
  static const String smartHub = SmartFeaturePaths.hub;
  static const String smartOfflineForms = SmartFeaturePaths.offlineForms;
  static const String smartSyncQueue = SmartFeaturePaths.syncQueue;
  static const String smartAiComplaint = SmartFeaturePaths.aiComplaint;
  static const String smartOcrImport = SmartFeaturePaths.ocrImport;
  static const String smartDuplicates = SmartFeaturePaths.duplicates;
  static const String smartQrSecurity = SmartFeaturePaths.qrSecurity;
  static const String smartNotifications = SmartFeaturePaths.notifications;
  static const String smartCoverageAnalytics =
      SmartFeaturePaths.coverageAnalytics;
  static const String smartOperationalMap = SmartFeaturePaths.operationalMap;

  static String dashboardForRole(UserRole role) => role.dashboardPath;

  static const Set<String> authRoutes = <String>{login, register};

  static const Set<String> sharedAuthenticatedRoutes = <String>{
    profile,
    notifications,
    settings,
    accessDenied,
    smartHub,
    smartAiComplaint,
    smartQrSecurity,
    smartNotifications,
    smartOperationalMap,
  };

  /// Operational smart routes accessible to humanitarian staff roles
  /// (`super_admin`, `shelter_manager`, `organization_manager`, `field_worker`).
  static const Set<String> staffSmartRoutes = <String>{
    smartOcrImport,
    smartOfflineForms,
    smartSyncQueue,
    smartDuplicates,
    smartCoverageAnalytics,
  };

  static const Set<UserRole> staffRoles = <UserRole>{
    UserRole.superAdmin,
    UserRole.shelterManager,
    UserRole.organizationManager,
    UserRole.fieldWorker,
  };
}
