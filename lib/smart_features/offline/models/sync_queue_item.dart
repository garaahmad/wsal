import 'dart:convert';

import '../../core/utils/json_parsing.dart';

/// Operation types supported by the offline synchronization queue.
enum SyncOperationType {
  createBeneficiary('create_beneficiary'),
  createNeed('create_need'),
  createServiceRequest('create_service_request'),
  submitComplaint('submit_complaint'),
  markNotificationRead('mark_notification_read'),
  reviewDuplicate('review_duplicate');

  const SyncOperationType(this.wireValue);
  final String wireValue;

  static SyncOperationType fromWireValue(String raw) {
    return values.firstWhere(
      (value) => value.wireValue == raw,
      orElse: () => SyncOperationType.createBeneficiary,
    );
  }
}

/// Queue state of an outbound synchronization item.
enum SyncQueueStatus {
  pending('pending'),
  inProgress('in_progress'),
  synced('synced'),
  failed('failed'),
  conflict('conflict');

  const SyncQueueStatus(this.wireValue);
  final String wireValue;

  static SyncQueueStatus fromWireValue(String raw) {
    return values.firstWhere(
      (value) => value.wireValue == raw,
      orElse: () => SyncQueueStatus.pending,
    );
  }
}

/// Durable entry inside SQLite `sync_queue`.
class SyncQueueItem {
  const SyncQueueItem({
    required this.id,
    required this.localRecordId,
    required this.operationType,
    required this.endpoint,
    required this.httpMethod,
    required this.idempotencyKey,
    required this.payload,
    required this.status,
    required this.retryCount,
    required this.maxRetries,
    required this.createdAt,
    required this.updatedAt,
    this.nextRetryAt,
    this.lastError,
    this.serverSnapshot,
  });

  final String id;
  final String localRecordId;
  final SyncOperationType operationType;
  final String endpoint;
  final String httpMethod;
  final String idempotencyKey;
  final Map<String, dynamic> payload;
  final SyncQueueStatus status;
  final int retryCount;
  final int maxRetries;
  final DateTime? nextRetryAt;
  final String? lastError;
  final Map<String, dynamic>? serverSnapshot;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get canRetry =>
      (status == SyncQueueStatus.failed || status == SyncQueueStatus.pending) &&
      retryCount < maxRetries;

  SyncQueueItem copyWith({
    Map<String, dynamic>? payload,
    SyncQueueStatus? status,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetry = false,
    String? lastError,
    bool clearError = false,
    Map<String, dynamic>? serverSnapshot,
    bool clearServerSnapshot = false,
    DateTime? updatedAt,
  }) {
    return SyncQueueItem(
      id: id,
      localRecordId: localRecordId,
      operationType: operationType,
      endpoint: endpoint,
      httpMethod: httpMethod,
      idempotencyKey: idempotencyKey,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      maxRetries: maxRetries,
      nextRetryAt: clearNextRetry ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearError ? null : (lastError ?? this.lastError),
      serverSnapshot: clearServerSnapshot
          ? null
          : (serverSnapshot ?? this.serverSnapshot),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toDbRow() {
    return <String, Object?>{
      'id': id,
      'local_record_id': localRecordId,
      'operation_type': operationType.wireValue,
      'endpoint': endpoint,
      'http_method': httpMethod,
      'idempotency_key': idempotencyKey,
      'payload_json': jsonEncode(payload),
      'status': status.wireValue,
      'retry_count': retryCount,
      'max_retries': maxRetries,
      'next_retry_at': nextRetryAt?.toUtc().toIso8601String(),
      'last_error': lastError,
      'server_snapshot_json': serverSnapshot == null
          ? null
          : jsonEncode(serverSnapshot),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SyncQueueItem.fromDbRow(Map<String, Object?> row) {
    final snapshotRaw = row['server_snapshot_json'] as String?;
    return SyncQueueItem(
      id: row['id']! as String,
      localRecordId: row['local_record_id']! as String,
      operationType: SyncOperationType.fromWireValue(
        row['operation_type']! as String,
      ),
      endpoint: row['endpoint']! as String,
      httpMethod: row['http_method']! as String,
      idempotencyKey: row['idempotency_key']! as String,
      payload: SmartJson.asMap(
        jsonDecode(row['payload_json']! as String),
        context: 'sync_queue_item',
      ),
      status: SyncQueueStatus.fromWireValue(row['status']! as String),
      retryCount: (row['retry_count'] as int?) ?? 0,
      maxRetries: (row['max_retries'] as int?) ?? 5,
      nextRetryAt: row['next_retry_at'] == null
          ? null
          : DateTime.tryParse(row['next_retry_at']! as String),
      lastError: row['last_error'] as String?,
      serverSnapshot: snapshotRaw == null
          ? null
          : SmartJson.asMap(
              jsonDecode(snapshotRaw),
              context: 'sync_server_snapshot',
            ),
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}
