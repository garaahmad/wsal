import 'package:uuid/uuid.dart';

import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/json_parsing.dart';
import '../../offline/models/sync_queue_item.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../models/smart_notification.dart';
import 'push_notification_bridge.dart';

/// Repository synchronizing AccessBridge notifications with the backend and
/// maintaining offline-resilient read/unread state in SQLite.
class SmartNotificationsRepository {
  SmartNotificationsRepository({
    required this._apiClient,
    required this._offlineStore,
    required this._connectivity,
    required this._pushBridge,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final ConnectivityMonitor _connectivity;
  final PushNotificationBridge _pushBridge;
  final Uuid _uuid;

  PushNotificationBridge get pushBridge => _pushBridge;

  /// Fetches notifications from backend when online and updates local SQLite cache.
  Future<List<SmartNotification>> fetchNotifications() async {
    final online = await _connectivity.isOnline();
    if (!online) {
      return _readCached();
    }

    try {
      final response = await _apiClient.get(SmartEndpoints.notifications);
      final rawList = response.requireJsonList(listKey: 'notifications');
      final parsed = rawList
          .map(
            (item) => SmartNotification.fromJson(
              SmartJson.asMap(item, context: 'smart_notification'),
            ),
          )
          .toList(growable: false);
      await _offlineStore.upsertCachedNotifications(
        parsed.map((n) => n.toJson()).toList(growable: false),
      );
      return parsed;
    } on SmartNetworkException {
      return _readCached();
    }
  }

  /// Marks a notification as read locally immediately and syncs with backend
  /// (or enqueues in SQLite sync queue if offline).
  Future<void> markAsRead(String notificationId) async {
    await _offlineStore.markCachedNotificationRead(notificationId);

    final online = await _connectivity.isOnline();
    if (!online) {
      await _offlineStore.enqueueOperation(
        localRecordId: notificationId,
        operationType: SyncOperationType.markNotificationRead,
        endpoint: SmartEndpoints.notificationRead(notificationId),
        httpMethod: 'PATCH',
        payload: const <String, dynamic>{'is_read': true},
        idempotencyKey: 'notif-read-$notificationId',
      );
      return;
    }

    try {
      await _apiClient.patch(
        SmartEndpoints.notificationRead(notificationId),
        body: const <String, dynamic>{'is_read': true},
        idempotencyKey: 'notif-read-$notificationId',
      );
    } on SmartNetworkException {
      await _offlineStore.enqueueOperation(
        localRecordId: notificationId,
        operationType: SyncOperationType.markNotificationRead,
        endpoint: SmartEndpoints.notificationRead(notificationId),
        httpMethod: 'PATCH',
        payload: const <String, dynamic>{'is_read': true},
        idempotencyKey: 'notif-read-$notificationId',
      );
    }
  }

  /// Marks all notifications as read locally and syncs with backend.
  Future<void> markAllAsRead() async {
    await _offlineStore.markAllCachedNotificationsRead();

    final online = await _connectivity.isOnline();
    if (!online) {
      await _offlineStore.enqueueOperation(
        localRecordId: 'all-notifications',
        operationType: SyncOperationType.markNotificationRead,
        endpoint: SmartEndpoints.notificationsReadAll,
        httpMethod: 'POST',
        payload: const <String, dynamic>{'mark_all_read': true},
        idempotencyKey: _uuid.v4(),
      );
      return;
    }

    try {
      await _apiClient.post(
        SmartEndpoints.notificationsReadAll,
        body: const <String, dynamic>{'mark_all_read': true},
        idempotencyKey: _uuid.v4(),
      );
    } on SmartNetworkException {
      await _offlineStore.enqueueOperation(
        localRecordId: 'all-notifications',
        operationType: SyncOperationType.markNotificationRead,
        endpoint: SmartEndpoints.notificationsReadAll,
        httpMethod: 'POST',
        payload: const <String, dynamic>{'mark_all_read': true},
        idempotencyKey: _uuid.v4(),
      );
    }
  }

  /// Registers push device token ONLY when push credentials & infrastructure exist.
  Future<bool> registerPushDeviceIfConfigured() async {
    if (!_pushBridge.isInfrastructureConfigured) {
      return false;
    }
    final token = await _pushBridge.requestDeviceToken();
    if (token == null || token.trim().isEmpty) {
      return false;
    }
    await _apiClient.post(
      SmartEndpoints.pushDeviceRegister,
      body: <String, dynamic>{
        'platform': 'android',
        'device_token': token.trim(),
      },
      idempotencyKey: _uuid.v4(),
    );
    return true;
  }

  Future<List<SmartNotification>> _readCached() async {
    final rows = await _offlineStore.getCachedNotifications();
    return rows.map(SmartNotification.fromJson).toList(growable: false);
  }
}
