/// Centralized API route paths relative to `AppConfig.apiBaseUrl`.
///
/// Auth & platform routes match Core Agent (`feature/flutter`).
/// Feature routes cover all 13 AccessBridge user-facing modules.
abstract final class ApiEndpoints {
  // Authentication (Core Agent contract)
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String logout = '/auth/logout';
  static const String refreshToken = '/auth/refresh';
  static const String currentUser = '/auth/me';

  // Account & Platform (Core Agent contract)
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String dashboardSummary = '/dashboard/summary';

  // Beneficiary & Registration
  static const String beneficiaryDashboard = '/beneficiaries/me/dashboard';
  static const String beneficiaryRegister = '/beneficiaries/register';
  static const String beneficiaryAidHistory = '/beneficiaries/me/aid-history';

  // Needs Management
  static const String needs = '/needs';
  static String needDetail(String id) => '/needs/$id';

  // Service Requests
  static const String serviceRequests = '/service-requests';
  static String serviceRequestDetail(String id) => '/service-requests/$id';

  // Confidential Complaints (anonymous submit + private tracking lookup)
  static const String anonymousComplaints = '/complaints/anonymous';
  static String trackComplaint(String trackingRef) =>
      '/complaints/track/$trackingRef';
  static const String confidentialComplaintQueue = '/admin/complaints/confidential';

  // Organization Dashboard
  static const String organizationDashboard = '/organization/dashboard';
  static const String organizationReferrals = '/organization/referrals';
  static String referralAction(String id) => '/organization/referrals/$id/status';
  static const String organizationServices = '/organization/services';
  static const String aidDistributions = '/aid-distributions';
  static const String organizationProfile = '/organization/profile';

  // Shelter Manager Dashboard
  static const String shelterManagerDashboard = '/shelter-manager/dashboard';
  static String resolveDuplicate(String id) =>
      '/shelter-manager/duplicates/$id/resolve';
  static const String fieldVisitRequests = '/field-visits';
  static String fieldVisitDecision(String id) => '/admin/field-visits/$id/decision';

  // Super Admin Dashboard
  static const String superAdminDashboard = '/admin/dashboard';
  static String organizationStatus(String id) => '/admin/organizations/$id/status';
  static String userVerification(String id) => '/admin/users/$id/verify';

  // Opportunities
  static const String opportunities = '/opportunities';
  static String opportunityIntent(String id) => '/opportunities/$id/open-intent';

  // Notifications Actions
  static String markNotificationRead(String id) => '/notifications/$id/read';
  static const String markAllNotificationsRead = '/notifications/read-all';

  // QR Features
  static const String beneficiaryQrToken = '/qr/beneficiary-token';
  static const String verifyQrToken = '/qr/verify';

  // Shelters & Authorized Service Locations Map (no beneficiary coordinates)
  static const String mapLocations = '/map/locations';
  static const String shelters = '/shelters';
}
