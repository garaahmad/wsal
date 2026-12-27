import 'package:uuid/uuid.dart';

import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/json_parsing.dart';
import '../../offline/models/sync_queue_item.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../models/duplicate_warning.dart';

/// Repository managing backend duplicate warnings and human-only review updates.
///
/// POLICY: This repository intentionally exposes NO auto-merge capability.
/// Records can only be marked with human review dispositions (`flagged_duplicate`,
/// `confirmed_distinct`, or `escalated`) for authorized humanitarian staff.
class DuplicateDetectionRepository {
  DuplicateDetectionRepository({
    required this._apiClient,
    required this._offlineStore,
    required this._connectivity,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final ConnectivityMonitor _connectivity;
  final Uuid _uuid;

  /// Fetches duplicate warnings from backend when online, falling back cleanly
  /// to SQLite local cache when offline or unreachable.
  Future<List<DuplicateWarning>> fetchWarnings() async {
    final online = await _connectivity.isOnline();
    if (!online) {
      return _offlineStore.getDuplicateWarnings();
    }

    try {
      final response = await _apiClient.get(SmartEndpoints.duplicateWarnings);
      final rawList = response.requireJsonList(listKey: 'warnings');
      final parsed = rawList
          .map(
            (item) => DuplicateWarning.fromJson(
              SmartJson.asMap(item, context: 'duplicate_warning'),
            ),
          )
          .toList(growable: false);
      await _offlineStore.upsertDuplicateWarnings(parsed);
      return parsed;
    } on SmartNetworkException {
      return _offlineStore.getDuplicateWarnings();
    }
  }

  /// Submits a human review status update for a duplicate warning.
  ///
  /// NEVER triggers automatic record merging.
  Future<DuplicateWarning> submitReviewDecision({
    required DuplicateWarning warning,
    required DuplicateReviewStatus newStatus,
    String? notes,
  }) async {
    final updated = warning.copyWith(
      reviewStatus: newStatus,
      reviewNotes: notes?.trim(),
      updatedAt: DateTime.now().toUtc(),
    );

    await _offlineStore.updateDuplicateWarningReview(
      warningId: warning.id,
      status: newStatus,
      notes: notes?.trim(),
    );

    final payload = <String, dynamic>{
      'review_status': newStatus.wireValue,
      'auto_merge': false,
      if (notes != null && notes.trim().isNotEmpty) 'review_notes': notes.trim(),
    };

    final online = await _connectivity.isOnline();
    if (!online) {
      await _offlineStore.enqueueOperation(
        localRecordId: warning.id,
        operationType: SyncOperationType.reviewDuplicate,
        endpoint: SmartEndpoints.duplicateReview(warning.id),
        httpMethod: 'PATCH',
        payload: payload,
        idempotencyKey: _uuid.v4(),
      );
      return updated;
    }

    try {
      await _apiClient.patch(
        SmartEndpoints.duplicateReview(warning.id),
        body: payload,
        idempotencyKey: _uuid.v4(),
      );
    } on SmartNetworkException {
      await _offlineStore.enqueueOperation(
        localRecordId: warning.id,
        operationType: SyncOperationType.reviewDuplicate,
        endpoint: SmartEndpoints.duplicateReview(warning.id),
        httpMethod: 'PATCH',
        payload: payload,
        idempotencyKey: _uuid.v4(),
      );
    }

    return updated;
  }
}
