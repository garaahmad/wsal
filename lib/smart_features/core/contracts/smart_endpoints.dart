/// Centralized backend endpoint paths for AccessBridge smart mobile features.
///
/// Paths are relative to Core Flutter's `AppConfig.apiBaseUrl` (e.g. `/api/v1`),
/// ensuring zero duplication of base URL or authentication configuration.
abstract final class SmartEndpoints {
  // Feature 1 — AI Complaint Formatter (all AI orchestration stays on backend)
  static const String aiFormatComplaint = '/ai/complaints/format';
  static const String complaints = '/complaints';

  // Feature 2 — Gemini AI Document Intelligence (OCR job workflow)
  static const String ocrExtract = '/ocr/extract';
  static String ocrJob(String jobId) => '/ocr/jobs/$jobId';
  static String ocrJobRecords(String jobId) => '/ocr/jobs/$jobId/records';
  static String ocrJobRecord(String jobId, String recordId) =>
      '/ocr/jobs/$jobId/records/$recordId';
  static String ocrJobApprove(String jobId) => '/ocr/jobs/$jobId/approve';
  static String ocrJobCancel(String jobId) => '/ocr/jobs/$jobId/cancel';

  // Feature 3 — Duplicate Detection
  static const String duplicateWarnings = '/duplicates/warnings';
  static String duplicateReview(String warningId) =>
      '/duplicates/warnings/$warningId/review';

  // Feature 4 — Offline-First Sync Targets
  static const String beneficiaries = '/beneficiaries';
  static const String needs = '/needs';
  static const String serviceRequests = '/service-requests';

  // Feature 5 — QR Security
  static const String qrVerify = '/qr/verify';
  static const String qrIssueToken = '/qr/token';

  // Feature 6 — Smart Notifications (aligned with Core ApiEndpoints.notifications)
  static const String notifications = '/notifications';
  static String notificationRead(String notificationId) =>
      '/notifications/$notificationId/read';
  static const String notificationsReadAll = '/notifications/read-all';
  static const String pushDeviceRegister = '/notifications/devices';

  // Feature 7 — Coverage Analytics
  static const String coverageAnalytics = '/analytics/coverage';

  // Feature 8 — Map Integration (authorized operational/public locations only)
  static const String operationalLocations = '/locations/operational';
}
