import 'dart:async';
import 'dart:math';

import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../duplicate_detection/models/duplicate_warning.dart';
import '../models/sync_queue_item.dart';
import '../models/sync_result.dart';
import '../storage/offline_store.dart';
import 'connectivity_monitor.dart';

/// Idempotent FIFO synchronization engine for AccessBridge offline-first mode.
///
/// Safety guarantees:
/// 1. Concurrency lock prevents overlapping sync runs from double-submitting.
/// 2. Every mutation sends its stable `Idempotency-Key` header.
/// 3. HTTP 409 conflicts capture the server snapshot and pause for human review —
///    NEVER silently overwriting server data.
/// 4. Locally entered data is always preserved across network, timeout, auth,
///    and server failures.
class OfflineSyncEngine {
  OfflineSyncEngine({
    required this._store,
    required this._apiClient,
    required this._connectivity,
    DateTime Function()? clock,
    this._baseBackoff = const Duration(seconds: 5),
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final OfflineStore _store;
  final SmartApiClient _apiClient;
  final ConnectivityMonitor _connectivity;
  final DateTime Function() _clock;
  final Duration _baseBackoff;

  final StreamController<SyncDashboardState> _stateController =
      StreamController<SyncDashboardState>.broadcast();

  bool _isSyncing = false;
  DateTime? _lastSyncedAt;
  String? _lastMessage;

  bool get isSyncing => _isSyncing;

  Stream<SyncDashboardState> get stateStream => _stateController.stream;

  /// Computes current queue health snapshot for UI badges and dashboards.
  Future<SyncDashboardState> getDashboardState() async {
    final online = await _connectivity.isOnline();
    final items = await _store.getSyncQueueItems();
    var pending = 0;
    var failed = 0;
    var conflict = 0;
    var synced = 0;

    for (final item in items) {
      switch (item.status) {
        case SyncQueueStatus.pending:
        case SyncQueueStatus.inProgress:
          pending++;
        case SyncQueueStatus.failed:
          failed++;
        case SyncQueueStatus.conflict:
          conflict++;
        case SyncQueueStatus.synced:
          synced++;
      }
    }

    final snapshot = SyncDashboardState(
      isOnline: online,
      isSyncing: _isSyncing,
      pendingCount: pending,
      failedCount: failed,
      conflictCount: conflict,
      syncedCount: synced,
      lastSyncedAt: _lastSyncedAt,
      lastMessage: _lastMessage,
    );
    if (!_stateController.isClosed) {
      _stateController.add(snapshot);
    }
    return snapshot;
  }

  /// Executes one guarded synchronization pass over pending (and optionally failed) items.
  Future<SyncRunSummary> synchronize({bool forceRetryFailed = false}) async {
    final now = _clock();
    if (_isSyncing) {
      return SyncRunSummary(
        processedCount: 0,
        syncedCount: 0,
        failedCount: 0,
        conflictCount: 0,
        skippedOffline: false,
        duplicateWarnings: const <DuplicateWarning>[],
        completedAt: now,
      );
    }

    // Acquire lock synchronously before any await to prevent overlapping runs.
    _isSyncing = true;

    try {
      final online = await _connectivity.isOnline();
      if (!online) {
        _lastMessage =
            'Device is offline. Local submissions remain safely queued.';
        return SyncRunSummary(
          processedCount: 0,
          syncedCount: 0,
          failedCount: 0,
          conflictCount: 0,
          skippedOffline: true,
          duplicateWarnings: const <DuplicateWarning>[],
          completedAt: _clock(),
        );
      }

      await getDashboardState();

      var processed = 0;
      var synced = 0;
      var failed = 0;
      var conflicts = 0;
      final discoveredWarnings = <DuplicateWarning>[];

      final candidates = await _store.getSyncQueueItems(
        statuses: const <SyncQueueStatus>[
          SyncQueueStatus.pending,
          SyncQueueStatus.failed,
        ],
      );

      for (final item in candidates) {
        if (!_isEligibleForAttempt(item, forceRetryFailed: forceRetryFailed)) {
          continue;
        }
        processed++;
        await _store.markQueueItemInProgress(item.id);

        try {
          final response = await _dispatch(item);
          final parsed = _extractSuccessMetadata(response);
          if (parsed.warnings.isNotEmpty) {
            await _store.upsertDuplicateWarnings(parsed.warnings);
            discoveredWarnings.addAll(parsed.warnings);
          }

          await _store.markQueueItemSynced(
            queueItemId: item.id,
            serverId: parsed.serverId,
            serverVersion: parsed.serverVersion,
            duplicateFlagged: parsed.warnings.isNotEmpty,
          );
          synced++;
        } on SmartConflictException catch (conflict) {
          conflicts++;
          final warnings = conflict.duplicateWarnings
              .map(DuplicateWarning.fromJson)
              .toList(growable: false);
          if (warnings.isNotEmpty) {
            await _store.upsertDuplicateWarnings(warnings);
            discoveredWarnings.addAll(warnings);
          }
          await _store.markQueueItemConflict(
            queueItemId: item.id,
            conflictMessage: conflict.message,
            serverSnapshot: conflict.serverSnapshot,
            serverVersion: conflict.serverVersion,
          );
        } on SmartAuthException catch (authError) {
          failed++;
          await _store.markQueueItemFailed(
            queueItemId: item.id,
            errorMessage:
                'Authentication required before syncing: ${authError.message}',
            nextRetryCount: item.retryCount,
          );
          _lastMessage = 'Session expired. Local records were preserved.';
          break;
        } on SmartValidationException catch (validationError) {
          failed++;
          final detail = validationError.fieldErrors.isEmpty
              ? validationError.message
              : '${validationError.message} (${validationError.fieldErrors.keys.join(', ')})';
          await _store.markQueueItemFailed(
            queueItemId: item.id,
            errorMessage: detail,
            nextRetryCount: item.maxRetries,
          );
        } on SmartFeatureException catch (error) {
          failed++;
          final nextRetry = item.retryCount + 1;
          await _store.markQueueItemFailed(
            queueItemId: item.id,
            errorMessage: error.message,
            nextRetryCount: nextRetry,
            nextRetryAt: _computeNextRetryAt(nextRetry),
          );
        } catch (error) {
          failed++;
          final nextRetry = item.retryCount + 1;
          await _store.markQueueItemFailed(
            queueItemId: item.id,
            errorMessage: 'Unexpected synchronization error: $error',
            nextRetryCount: nextRetry,
            nextRetryAt: _computeNextRetryAt(nextRetry),
          );
        }
      }

      if (synced > 0) {
        _lastSyncedAt = _clock();
      }
      _lastMessage = _formatRunSummary(
        processed: processed,
        synced: synced,
        failed: failed,
        conflicts: conflicts,
      );

      return SyncRunSummary(
        processedCount: processed,
        syncedCount: synced,
        failedCount: failed,
        conflictCount: conflicts,
        skippedOffline: false,
        duplicateWarnings: discoveredWarnings,
        completedAt: _clock(),
      );
    } finally {
      _isSyncing = false;
      await getDashboardState();
    }
  }

  /// Retries a single failed queue item immediately if connectivity is present.
  Future<SyncRunSummary> retryItem(String queueItemId) async {
    await _store.resetFailedItemForRetry(queueItemId);
    return synchronize(forceRetryFailed: true);
  }

  /// Resolves a 409 sync conflict using an explicit human-selected strategy.
  Future<void> resolveConflict({
    required String queueItemId,
    required ConflictResolutionChoice choice,
    Map<String, dynamic>? reviewedPayload,
    String? baseServerVersion,
  }) async {
    switch (choice) {
      case ConflictResolutionChoice.acceptServerSnapshot:
        await _store.acceptServerConflictResolution(queueItemId: queueItemId);
        _lastMessage =
            'Accepted server version; local submission preserved in audit metadata.';
      case ConflictResolutionChoice.resubmitWithReviewedChanges:
        final item = await _store.getSyncQueueItemById(queueItemId);
        if (item == null) return;
        await _store.requeueReviewedConflictRevision(
          queueItemId: queueItemId,
          reviewedPayload: reviewedPayload ?? item.payload,
          baseServerVersion: baseServerVersion,
        );
        _lastMessage = 'Reviewed revision queued with a new idempotency key.';
      case ConflictResolutionChoice.keepForSupervisorReview:
        _lastMessage = 'Conflict kept paused locally for supervisor review.';
    }
    await getDashboardState();
  }

  bool _isEligibleForAttempt(
    SyncQueueItem item, {
    required bool forceRetryFailed,
  }) {
    if (item.status == SyncQueueStatus.pending) {
      return true;
    }
    if (item.status != SyncQueueStatus.failed) {
      return false;
    }
    if (forceRetryFailed) {
      return true;
    }
    if (item.retryCount >= item.maxRetries) {
      return false;
    }
    final retryAfter = item.nextRetryAt;
    if (retryAfter == null) return true;
    return !_clock().isBefore(retryAfter);
  }

  DateTime _computeNextRetryAt(int retryCount) {
    final multiplier = pow(2, min(retryCount - 1, 6)).toInt();
    final delay = Duration(
      milliseconds: min(
        _baseBackoff.inMilliseconds * multiplier,
        const Duration(minutes: 10).inMilliseconds,
      ),
    );
    return _clock().add(delay);
  }

  Future<SmartApiResponse> _dispatch(SyncQueueItem item) {
    final method = item.httpMethod.toUpperCase();
    return switch (method) {
      'PUT' => _apiClient.put(
        item.endpoint,
        body: item.payload,
        idempotencyKey: item.idempotencyKey,
      ),
      'PATCH' => _apiClient.patch(
        item.endpoint,
        body: item.payload,
        idempotencyKey: item.idempotencyKey,
      ),
      _ => _apiClient.post(
        item.endpoint,
        body: item.payload,
        idempotencyKey: item.idempotencyKey,
      ),
    };
  }

  _SyncSuccessMetadata _extractSuccessMetadata(SmartApiResponse response) {
    final data = response.data;
    if (data is! Map) {
      return const _SyncSuccessMetadata();
    }
    final map = Map<String, dynamic>.from(data);
    final nestedData = map['data'] is Map
        ? Map<String, dynamic>.from(map['data'] as Map)
        : map;

    final serverId =
        nestedData['id']?.toString() ??
        nestedData['record_id']?.toString() ??
        map['id']?.toString();
    final serverVersion =
        nestedData['version']?.toString() ?? map['version']?.toString();

    final warningsRaw =
        map['duplicate_warnings'] ??
        nestedData['duplicate_warnings'] ??
        map['duplicates'];
    final warnings = <DuplicateWarning>[];
    if (warningsRaw is List) {
      for (final raw in warningsRaw) {
        if (raw is Map) {
          warnings.add(
            DuplicateWarning.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      }
    }

    return _SyncSuccessMetadata(
      serverId: serverId,
      serverVersion: serverVersion,
      warnings: warnings,
    );
  }

  String _formatRunSummary({
    required int processed,
    required int synced,
    required int failed,
    required int conflicts,
  }) {
    if (processed == 0) {
      return 'All local records are up to date.';
    }
    final parts = <String>[
      if (synced > 0) '$synced synced',
      if (failed > 0) '$failed failed',
      if (conflicts > 0) '$conflicts conflict(s)',
    ];
    return 'Sync finished: ${parts.join(', ')}.';
  }

  Future<void> dispose() async {
    await _stateController.close();
  }
}

class _SyncSuccessMetadata {
  const _SyncSuccessMetadata({
    this.serverId,
    this.serverVersion,
    this.warnings = const <DuplicateWarning>[],
  });

  final String? serverId;
  final String? serverVersion;
  final List<DuplicateWarning> warnings;
}
