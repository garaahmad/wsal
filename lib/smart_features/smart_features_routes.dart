import 'package:go_router/go_router.dart';

import 'ai_complaint/presentation/ai_complaint_screen.dart';
import 'analytics/presentation/coverage_analytics_screen.dart';
import 'duplicate_detection/presentation/duplicate_review_screen.dart';
import 'map_integration/presentation/operational_map_screen.dart';
import 'notifications/presentation/notifications_screen.dart';
import 'ocr_import/presentation/ocr_import_screen.dart';
import 'offline/presentation/offline_forms_screen.dart';
import 'offline/presentation/sync_queue_screen.dart';
import 'qr_security/presentation/qr_security_screen.dart';

/// Canonical GoRouter paths for all AccessBridge smart & offline modules.
abstract final class SmartFeaturePaths {
  static const String hub = '/smart';
  static const String offlineForms = '/smart/offline-forms';
  static const String syncQueue = '/smart/sync-queue';
  static const String aiComplaint = '/smart/complaints/ai';
  static const String ocrImport = '/smart/ocr-import';
  static const String duplicates = '/smart/duplicates';
  static const String qrSecurity = '/smart/qr';
  static const String notifications = '/smart/notifications';
  static const String coverageAnalytics = '/smart/analytics';
  static const String operationalMap = '/smart/map';
}

/// Composable GoRouter routes that Core Flutter can spread directly into its
/// root router without any merge conflicts.
abstract final class SmartFeaturesRouter {
  static List<RouteBase> buildFeatureRoutes() {
    return <RouteBase>[
      GoRoute(
        path: SmartFeaturePaths.offlineForms,
        builder: (context, state) => OfflineFormsScreen(
          onOpenSyncQueue: () => context.push(SmartFeaturePaths.syncQueue),
        ),
      ),
      GoRoute(
        path: SmartFeaturePaths.syncQueue,
        builder: (context, state) => const SyncQueueScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.aiComplaint,
        builder: (context, state) => const AiComplaintScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.ocrImport,
        builder: (context, state) => const OcrImportScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.duplicates,
        builder: (context, state) => const DuplicateReviewScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.qrSecurity,
        builder: (context, state) => const QrSecurityScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.notifications,
        builder: (context, state) => SmartNotificationsScreen(
          onNavigateToRoute: (target) {
            if (target.startsWith('/')) {
              context.push(target);
            }
          },
        ),
      ),
      GoRoute(
        path: SmartFeaturePaths.coverageAnalytics,
        builder: (context, state) => const CoverageAnalyticsScreen(),
      ),
      GoRoute(
        path: SmartFeaturePaths.operationalMap,
        builder: (context, state) => const OperationalMapScreen(),
      ),
    ];
  }
}
