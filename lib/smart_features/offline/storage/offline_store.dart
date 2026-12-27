import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/contracts/smart_endpoints.dart';
import '../../duplicate_detection/models/duplicate_warning.dart';
import '../models/offline_record.dart';
import '../models/sync_queue_item.dart';
import 'offline_database.dart';

/// Persistent local store backed by SQLite for offline-first mobile operations.
///
/// Guarantees:
/// - Atomic local record + sync queue writes inside SQLite transactions.
/// - Idempotent queueing keyed by `idempotency_key` to prevent duplicate submits.
/// - Preservation of local records and server conflict snapshots without silent overwrite.
class OfflineStore {
  OfflineStore({
    required this._database,
    Uuid? uuid,
    DateTime Function()? clock,
  }) : _uuid = uuid ?? const Uuid(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  final AccessBridgeOfflineDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _clock;

  /// Saves an offline beneficiary registration atomically with its sync queue job.
  Future<OfflineRecord> saveOfflineBeneficiary(
    OfflineBeneficiaryInput input, {
    String? idempotencyKey,
  }) {
    return saveOfflineRecordAndEnqueue(
      recordType: OfflineRecordType.beneficiary,
      operationType: SyncOperationType.createBeneficiary,
      endpoint: SmartEndpoints.beneficiaries,
      httpMethod: 'POST',
      payload: input.toPayload(),
      idempotencyKey: idempotencyKey,
    );
  }

  /// Saves an offline need registration atomically with its sync queue job.
  Future<OfflineRecord> saveOfflineNeed(
    OfflineNeedInput input, {
    String? idempotencyKey,
  }) {
    return saveOfflineRecordAndEnqueue(
      recordType: OfflineRecordType.need,
      operationType: SyncOperationType.createNeed,
      endpoint: SmartEndpoints.needs,
      httpMethod: 'POST',
      payload: input.toPayload(),
      idempotencyKey: idempotencyKey,
    );
  }

  /// Saves an offline service request atomically with its sync queue job.
  Future<OfflineRecord> saveOfflineServiceRequest(
    OfflineServiceRequestInput input, {
    String? idempotencyKey,
  }) {
    return saveOfflineRecordAndEnqueue(
      recordType: OfflineRecordType.serviceRequest,
      operationType: SyncOperationType.createServiceRequest,
      endpoint: SmartEndpoints.serviceRequests,
      httpMethod: 'POST',
      payload: input.toPayload(),
      idempotencyKey: idempotencyKey,
    );
  }

  /// Saves any offline record and enqueues a matching idempotent sync job.
  ///
  /// If an identical [idempotencyKey] already exists locally, returns the
  /// existing persisted record instead of creating a duplicate submission.
  Future<OfflineRecord> saveOfflineRecordAndEnqueue({
    required OfflineRecordType recordType,
    required SyncOperationType operationType,
    required String endpoint,
    required String httpMethod,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
    int maxRetries = 5,
  }) async {
    final db = await _database.database;
    final effectiveKey = (idempotencyKey != null &&
            idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _uuid.v4();

    return db.transaction<OfflineRecord>((txn) async {
      final existingRows = await txn.query(
        'offline_records',
        where: 'idempotency_key = ?',
        whereArgs: <Object?>[effectiveKey],
        limit: 1,
      );
      if (existingRows.isNotEmpty) {
        return OfflineRecord.fromDbRow(existingRows.first);
      }

      final now = _clock();
      final localId = _uuid.v4();
      final queueId = _uuid.v4();

      final record = OfflineRecord(
        localId: localId,
        recordType: recordType,
        idempotencyKey: effectiveKey,
        payload: Map<String, dynamic>.from(payload),
        syncStatus: LocalSyncStatus.pending,
        createdAt: now,
        updatedAt: now,
      );

      final queueItem = SyncQueueItem(
        id: queueId,
        localRecordId: localId,
        operationType: operationType,
        endpoint: endpoint,
        httpMethod: httpMethod,
        idempotencyKey: effectiveKey,
        payload: Map<String, dynamic>.from(payload),
        status: SyncQueueStatus.pending,
        retryCount: 0,
        maxRetries: maxRetries,
        createdAt: now,
        updatedAt: now,
      );

      await txn.insert(
        'offline_records',
        record.toDbRow(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      await txn.insert(
        'sync_queue',
        queueItem.toDbRow(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      return record;
    });
  }

  /// Enqueues an auxiliary sync operation (e.g. notification read or duplicate review)
  /// without creating a form record in `offline_records`.
  Future<SyncQueueItem> enqueueOperation({
    required String localRecordId,
    required SyncOperationType operationType,
    required String endpoint,
    required String httpMethod,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
    int maxRetries = 5,
  }) async {
    final db = await _database.database;
    final effectiveKey = (idempotencyKey != null &&
            idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _uuid.v4();

    return db.transaction<SyncQueueItem>((txn) async {
      final existing = await txn.query(
        'sync_queue',
        where: 'idempotency_key = ?',
        whereArgs: <Object?>[effectiveKey],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return SyncQueueItem.fromDbRow(existing.first);
      }

      final now = _clock();
      final item = SyncQueueItem(
        id: _uuid.v4(),
        localRecordId: localRecordId,
        operationType: operationType,
        endpoint: endpoint,
        httpMethod: httpMethod,
        idempotencyKey: effectiveKey,
        payload: Map<String, dynamic>.from(payload),
        status: SyncQueueStatus.pending,
        retryCount: 0,
        maxRetries: maxRetries,
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('sync_queue', item.toDbRow());
      return item;
    });
  }

  Future<List<OfflineRecord>> getOfflineRecords({
    OfflineRecordType? type,
    LocalSyncStatus? status,
  }) async {
    final db = await _database.database;
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (type != null) {
      whereClauses.add('record_type = ?');
      whereArgs.add(type.wireValue);
    }
    if (status != null) {
      whereClauses.add('sync_status = ?');
      whereArgs.add(status.wireValue);
    }

    final rows = await db.query(
      'offline_records',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'created_at DESC',
    );
    return rows.map(OfflineRecord.fromDbRow).toList(growable: false);
  }

  Future<OfflineRecord?> getOfflineRecordById(String localId) async {
    final db = await _database.database;
    final rows = await db.query(
      'offline_records',
      where: 'local_id = ?',
      whereArgs: <Object?>[localId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OfflineRecord.fromDbRow(rows.first);
  }

  Future<List<SyncQueueItem>> getSyncQueueItems({
    List<SyncQueueStatus>? statuses,
  }) async {
    final db = await _database.database;
    String? where;
    List<Object?>? whereArgs;
    if (statuses != null && statuses.isNotEmpty) {
      final placeholders = List<String>.filled(statuses.length, '?').join(',');
      where = 'status IN ($placeholders)';
      whereArgs = statuses.map((s) => s.wireValue).toList(growable: false);
    }

    final rows = await db.query(
      'sync_queue',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncQueueItem.fromDbRow).toList(growable: false);
  }

  Future<SyncQueueItem?> getSyncQueueItemById(String queueItemId) async {
    final db = await _database.database;
    final rows = await db.query(
      'sync_queue',
      where: 'id = ?',
      whereArgs: <Object?>[queueItemId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SyncQueueItem.fromDbRow(rows.first);
  }

  Future<void> markQueueItemInProgress(String queueItemId) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sync_queue',
        columns: const <String>['local_record_id'],
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final localRecordId = rows.first['local_record_id']! as String;

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.inProgress.wireValue,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'sync_status': LocalSyncStatus.syncing.wireValue,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[localRecordId],
      );
    });
  }

  Future<void> markQueueItemSynced({
    required String queueItemId,
    String? serverId,
    String? serverVersion,
    bool duplicateFlagged = false,
  }) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sync_queue',
        columns: const <String>['local_record_id'],
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final localRecordId = rows.first['local_record_id']! as String;

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.synced.wireValue,
          'last_error': null,
          'next_retry_at': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'sync_status': duplicateFlagged
              ? LocalSyncStatus.duplicateFlagged.wireValue
              : LocalSyncStatus.synced.wireValue,
          'server_id': serverId,
          'server_version': serverVersion,
          'conflict_server_json': null,
          'last_error': null,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[localRecordId],
      );
    });
  }

  Future<void> markQueueItemFailed({
    required String queueItemId,
    required String errorMessage,
    required int nextRetryCount,
    DateTime? nextRetryAt,
  }) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sync_queue',
        columns: const <String>['local_record_id'],
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final localRecordId = rows.first['local_record_id']! as String;

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.failed.wireValue,
          'retry_count': nextRetryCount,
          'next_retry_at': nextRetryAt?.toUtc().toIso8601String(),
          'last_error': errorMessage,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'sync_status': LocalSyncStatus.failed.wireValue,
          'last_error': errorMessage,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[localRecordId],
      );
    });
  }

  /// Marks an operation as conflicted and stores the server's snapshot so the
  /// user can review both copies — NEVER silently overwriting server data.
  Future<void> markQueueItemConflict({
    required String queueItemId,
    required String conflictMessage,
    Map<String, dynamic>? serverSnapshot,
    String? serverVersion,
  }) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sync_queue',
        columns: const <String>['local_record_id'],
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final localRecordId = rows.first['local_record_id']! as String;

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.conflict.wireValue,
          'last_error': conflictMessage,
          'server_snapshot_json': serverSnapshot == null
              ? null
              : jsonEncode(serverSnapshot),
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'sync_status': LocalSyncStatus.conflict.wireValue,
          'server_version': serverVersion,
          'conflict_server_json': serverSnapshot == null
              ? null
              : jsonEncode(serverSnapshot),
          'last_error': conflictMessage,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[localRecordId],
      );
    });
  }

  /// Resets a failed queue item back to `pending` for explicit manual retry.
  Future<void> resetFailedItemForRetry(String queueItemId) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sync_queue',
        columns: const <String>['local_record_id', 'status'],
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      if (rows.first['status'] == SyncQueueStatus.synced.wireValue) {
        return;
      }
      final localRecordId = rows.first['local_record_id']! as String;

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.pending.wireValue,
          'next_retry_at': null,
          'last_error': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'sync_status': LocalSyncStatus.pending.wireValue,
          'last_error': null,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[localRecordId],
      );
    });
  }

  /// Resolves a conflict by accepting the authoritative server snapshot locally
  /// while preserving local entered fields under `preserved_local_submission`.
  Future<void> acceptServerConflictResolution({
    required String queueItemId,
  }) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final queueRows = await txn.query(
        'sync_queue',
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (queueRows.isEmpty) return;
      final item = SyncQueueItem.fromDbRow(queueRows.first);

      final mergedPayload = <String, dynamic>{
        if (item.serverSnapshot != null) ...item.serverSnapshot!,
        'preserved_local_submission': item.payload,
      };

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'status': SyncQueueStatus.synced.wireValue,
          'last_error': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'payload_json': jsonEncode(mergedPayload),
          'sync_status': LocalSyncStatus.synced.wireValue,
          'conflict_server_json': null,
          'last_error': null,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[item.localRecordId],
      );
    });
  }

  /// Resolves a conflict by saving user-reviewed edits and issuing a brand-new
  /// idempotency key with explicit `resolved_from_server_version` metadata.
  Future<void> requeueReviewedConflictRevision({
    required String queueItemId,
    required Map<String, dynamic> reviewedPayload,
    String? baseServerVersion,
  }) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    final freshKey = _uuid.v4();
    final enrichedPayload = <String, dynamic>{
      ...reviewedPayload,
      if (baseServerVersion != null && baseServerVersion.isNotEmpty)
        'base_version': baseServerVersion,
      'conflict_reviewed_by_user': true,
    };

    await db.transaction((txn) async {
      final queueRows = await txn.query(
        'sync_queue',
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
        limit: 1,
      );
      if (queueRows.isEmpty) return;
      final item = SyncQueueItem.fromDbRow(queueRows.first);

      await txn.update(
        'sync_queue',
        <String, Object?>{
          'idempotency_key': freshKey,
          'payload_json': jsonEncode(enrichedPayload),
          'status': SyncQueueStatus.pending.wireValue,
          'retry_count': 0,
          'next_retry_at': null,
          'last_error': null,
          'server_snapshot_json': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[queueItemId],
      );

      await txn.update(
        'offline_records',
        <String, Object?>{
          'idempotency_key': freshKey,
          'payload_json': jsonEncode(enrichedPayload),
          'sync_status': LocalSyncStatus.pending.wireValue,
          'conflict_server_json': null,
          'last_error': null,
          'updated_at': now,
        },
        where: 'local_id = ?',
        whereArgs: <Object?>[item.localRecordId],
      );
    });
  }

  // --- Duplicate Warnings Local Persistence ---

  Future<void> upsertDuplicateWarnings(List<DuplicateWarning> warnings) async {
    if (warnings.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final warning in warnings) {
        await txn.insert(
          'duplicate_warnings',
          warning.toDbRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<DuplicateWarning>> getDuplicateWarnings() async {
    final db = await _database.database;
    final rows = await db.query(
      'duplicate_warnings',
      orderBy: 'updated_at DESC',
    );
    return rows.map(DuplicateWarning.fromDbRow).toList(growable: false);
  }

  Future<void> updateDuplicateWarningReview({
    required String warningId,
    required DuplicateReviewStatus status,
    String? notes,
  }) async {
    final db = await _database.database;
    await db.update(
      'duplicate_warnings',
      <String, Object?>{
        'review_status': status.wireValue,
        'review_notes': notes,
        'updated_at': _clock().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[warningId],
    );
  }

  // --- Notification & Generic JSON Cache Persistence ---

  Future<void> upsertCachedNotifications(
    List<Map<String, dynamic>> notifications,
  ) async {
    final db = await _database.database;
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final item in notifications) {
        final id = item['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final isRead = item['is_read'] == true || item['is_read'] == 1 ? 1 : 0;
        await txn.insert(
          'cached_notifications',
          <String, Object?>{
            'id': id,
            'payload_json': jsonEncode(item),
            'is_read': isRead,
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<Map<String, dynamic>>> getCachedNotifications() async {
    final db = await _database.database;
    final rows = await db.query(
      'cached_notifications',
      orderBy: 'updated_at DESC',
    );
    return rows
        .map((row) {
          final parsed = Map<String, dynamic>.from(
            jsonDecode(row['payload_json']! as String) as Map,
          );
          parsed['is_read'] = (row['is_read'] as int? ?? 0) == 1;
          return parsed;
        })
        .toList(growable: false);
  }

  Future<void> markCachedNotificationRead(String notificationId) async {
    final db = await _database.database;
    final rows = await db.query(
      'cached_notifications',
      where: 'id = ?',
      whereArgs: <Object?>[notificationId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final parsed = Map<String, dynamic>.from(
      jsonDecode(rows.first['payload_json']! as String) as Map,
    );
    parsed['is_read'] = true;
    await db.update(
      'cached_notifications',
      <String, Object?>{
        'payload_json': jsonEncode(parsed),
        'is_read': 1,
        'updated_at': _clock().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[notificationId],
    );
  }

  Future<void> markAllCachedNotificationsRead() async {
    final db = await _database.database;
    final rows = await db.query('cached_notifications');
    final now = _clock().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final row in rows) {
        final parsed = Map<String, dynamic>.from(
          jsonDecode(row['payload_json']! as String) as Map,
        );
        parsed['is_read'] = true;
        await txn.update(
          'cached_notifications',
          <String, Object?>{
            'payload_json': jsonEncode(parsed),
            'is_read': 1,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: <Object?>[row['id']],
        );
      }
    });
  }

  Future<void> writeJsonCache(String cacheKey, Map<String, dynamic> data) async {
    final db = await _database.database;
    await db.insert(
      'cached_snapshots',
      <String, Object?>{
        'cache_key': cacheKey,
        'payload_json': jsonEncode(data),
        'updated_at': _clock().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> readJsonCache(String cacheKey) async {
    final db = await _database.database;
    final rows = await db.query(
      'cached_snapshots',
      where: 'cache_key = ?',
      whereArgs: <Object?>[cacheKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = jsonDecode(rows.first['payload_json']! as String);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }
}
