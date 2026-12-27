/// REST API paths for all 13 AccessBridge features, relative to Core's
/// `AppConfig.apiBaseUrl`.
///
/// Core authentication endpoints remain in `lib/core/constants/api_endpoints.dart`.
abstract final class FeatureApiEndpoints {
  // 1 & 2. Beneficiary Dashboard & Registration
  static const String beneficiaryDashboard = '/beneficiaries/me/dashboard';
  static const String beneficiaryRegister = '/beneficiaries/register';
  static const String beneficiaryAidHistory = '/beneficiaries/me/aid-history';

  // 3. Needs Management
  static const String needs = '/needs';
  static String needDetail(String id) => '/needs/$id';
  static String claimNeed(String id) => '/needs/$id/claim';

  // 4. Service Requests
  static const String serviceRequests = '/service-requests';
  static String serviceRequestDetail(String id) => '/service-requests/$id';

  // 5. Confidential Complaints (anonymous endpoints omit Bearer auth)
  static const String anonymousComplaints = '/complaints/anonymous';
  static String trackComplaint(String trackingRef) =>
      '/complaints/track/$trackingRef';
  static const String confidentialComplaintQueue =
      '/admin/complaints/confidential';

  // 6. Organization Dashboard
  static const String organizationDashboard = '/organization/dashboard';
  static String referralAction(String id) =>
      '/organization/referrals/$id/status';
  static const String organizationServices = '/organization/services';
  static String organizationServiceToggle(String id) =>
      '/organization/services/$id';
  static const String aidDistributions = '/aid-distributions';

  // 7. Shelter Manager Dashboard
  static const String shelterManagerDashboard = '/shelter-manager/dashboard';
  static String resolveDuplicate(String id) =>
      '/shelter-manager/duplicates/$id/resolve';
  static const String fieldVisitRequests = '/field-visits';
  static String fieldVisitDecision(String id) =>
      '/admin/field-visits/$id/decision';

  // 8. Super Admin Dashboard
  static const String superAdminDashboard = '/admin/dashboard';
  static String organizationStatus(String id) =>
      '/admin/organizations/$id/status';
  static String userVerification(String id) => '/admin/users/$id/verify';

  // 9. Opportunities
  static const String opportunities = '/opportunities';
  static String opportunityIntent(String id) => '/opportunities/$id/open-intent';

  // 10. Notifications
  static const String notifications = '/notifications';
  static String markNotificationRead(String id) => '/notifications/$id/read';
  static const String markAllNotificationsRead = '/notifications/read-all';

  // 12. QR Features
  static const String beneficiaryQrToken = '/qr/beneficiary-token';
  static const String verifyQrToken = '/qr/verify';

  // 13. Privacy-Safe Service Map & Shelters
  static const String mapLocations = '/map/locations';
  static const String shelters = '/shelters';
}
