import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai_complaint/data/ai_complaint_repository.dart';
import '../../analytics/data/analytics_repository.dart';
import '../../duplicate_detection/data/duplicate_repository.dart';
import '../../map_integration/data/operational_map_repository.dart';
import '../../notifications/data/notifications_repository.dart';
import '../../notifications/data/push_notification_bridge.dart';
import '../../ocr_import/data/document_picker_service.dart';
import '../../ocr_import/data/ocr_repository.dart';
import '../../offline/storage/offline_database.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../../offline/sync/sync_engine.dart';
import '../../qr_security/data/qr_security_repository.dart';
import 'smart_api_client.dart';
import 'smart_permissions.dart';

/// Base Dio provider consumed by all smart modules.
///
/// INTEGRATION WITH CORE FLUTTER:
/// Override this provider in `ProviderScope` with Core Flutter's authenticated
/// `DioClient.dio` so smart modules reuse the exact auth interceptor, token
/// refresh flow, and environment configuration without any duplication:
/// ```dart
/// ProviderScope(
///   overrides: [
///     smartDioProvider.overrideWith((ref) => ref.watch(dioClientProvider).dio),
///   ],
///   child: const AccessBridgeApp(),
/// )
/// ```
final smartDioProvider = Provider<Dio>((ref) {
  const configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );
  return Dio(
    BaseOptions(
      baseUrl: configuredBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      headers: const <String, dynamic>{'Accept': 'application/json'},
    ),
  );
});

final smartApiClientProvider = Provider<SmartApiClient>((ref) {
  return DioSmartApiClient(ref.watch(smartDioProvider));
});

final offlineDatabaseProvider = Provider<AccessBridgeOfflineDatabase>((ref) {
  final db = AccessBridgeOfflineDatabase();
  ref.onDispose(db.close);
  return db;
});

final offlineStoreProvider = Provider<OfflineStore>((ref) {
  return OfflineStore(database: ref.watch(offlineDatabaseProvider));
});

final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  return ConnectivityPlusMonitor();
});

final offlineSyncEngineProvider = Provider<OfflineSyncEngine>((ref) {
  final engine = OfflineSyncEngine(
    store: ref.watch(offlineStoreProvider),
    apiClient: ref.watch(smartApiClientProvider),
    connectivity: ref.watch(connectivityMonitorProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final smartPermissionGatewayProvider = Provider<SmartPermissionGateway>((ref) {
  return const DevicePermissionGateway();
});

final documentPickerServiceProvider = Provider<DocumentPickerService>((ref) {
  return DeviceDocumentPickerService(
    permissionGateway: ref.watch(smartPermissionGatewayProvider),
  );
});

final aiComplaintRepositoryProvider = Provider<AiComplaintRepository>((ref) {
  return AiComplaintRepository(
    apiClient: ref.watch(smartApiClientProvider),
    offlineStore: ref.watch(offlineStoreProvider),
    connectivity: ref.watch(connectivityMonitorProvider),
  );
});

final ocrImportRepositoryProvider = Provider<OcrImportRepository>((ref) {
  return OcrImportRepository(
    apiClient: ref.watch(smartApiClientProvider),
    offlineStore: ref.watch(offlineStoreProvider),
  );
});

final duplicateDetectionRepositoryProvider =
    Provider<DuplicateDetectionRepository>((ref) {
      return DuplicateDetectionRepository(
        apiClient: ref.watch(smartApiClientProvider),
        offlineStore: ref.watch(offlineStoreProvider),
        connectivity: ref.watch(connectivityMonitorProvider),
      );
    });

final qrSecurityRepositoryProvider = Provider<QrSecurityRepository>((ref) {
  return QrSecurityRepository(
    apiClient: ref.watch(smartApiClientProvider),
    permissionGateway: ref.watch(smartPermissionGatewayProvider),
  );
});

/// Override with a real FCM bridge ONLY if Firebase push credentials and
/// backend infrastructure exist in the target build flavor.
final pushNotificationBridgeProvider = Provider<PushNotificationBridge>((ref) {
  return const DisabledPushNotificationBridge();
});

final smartNotificationsRepositoryProvider =
    Provider<SmartNotificationsRepository>((ref) {
      return SmartNotificationsRepository(
        apiClient: ref.watch(smartApiClientProvider),
        offlineStore: ref.watch(offlineStoreProvider),
        connectivity: ref.watch(connectivityMonitorProvider),
        pushBridge: ref.watch(pushNotificationBridgeProvider),
      );
    });

final coverageAnalyticsRepositoryProvider =
    Provider<CoverageAnalyticsRepository>((ref) {
      return CoverageAnalyticsRepository(
        apiClient: ref.watch(smartApiClientProvider),
        offlineStore: ref.watch(offlineStoreProvider),
        connectivity: ref.watch(connectivityMonitorProvider),
      );
    });

final operationalMapRepositoryProvider = Provider<OperationalMapRepository>((
  ref,
) {
  return OperationalMapRepository(
    apiClient: ref.watch(smartApiClientProvider),
    offlineStore: ref.watch(offlineStoreProvider),
    connectivity: ref.watch(connectivityMonitorProvider),
  );
});
