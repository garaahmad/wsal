import 'dart:convert';

import '../../core/utils/json_parsing.dart';

/// Supported offline-first record types persisted locally in SQLite.
enum OfflineRecordType {
  beneficiary('beneficiary'),
  need('need'),
  serviceRequest('service_request'),
  complaint('complaint');

  const OfflineRecordType(this.wireValue);
  final String wireValue;

  static OfflineRecordType fromWireValue(String raw) {
    return values.firstWhere(
      (value) => value.wireValue == raw,
      orElse: () => OfflineRecordType.beneficiary,
    );
  }
}

/// Lifecycle state of a locally captured record.
enum LocalSyncStatus {
  pending('pending'),
  syncing('syncing'),
  synced('synced'),
  failed('failed'),
  conflict('conflict'),
  duplicateFlagged('duplicate_flagged');

  const LocalSyncStatus(this.wireValue);
  final String wireValue;

  static LocalSyncStatus fromWireValue(String raw) {
    return values.firstWhere(
      (value) => value.wireValue == raw,
      orElse: () => LocalSyncStatus.pending,
    );
  }
}

/// Generic envelope for any locally saved AccessBridge form record.
class OfflineRecord {
  const OfflineRecord({
    required this.localId,
    required this.recordType,
    required this.idempotencyKey,
    required this.payload,
    required this.syncStatus,
    required this.createdAt,
    required this.updatedAt,
    this.serverId,
    this.serverVersion,
    this.conflictServerSnapshot,
    this.lastError,
  });

  final String localId;
  final OfflineRecordType recordType;
  final String idempotencyKey;
  final Map<String, dynamic> payload;
  final LocalSyncStatus syncStatus;
  final String? serverId;
  final String? serverVersion;
  final Map<String, dynamic>? conflictServerSnapshot;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  OfflineRecord copyWith({
    Map<String, dynamic>? payload,
    LocalSyncStatus? syncStatus,
    String? serverId,
    String? serverVersion,
    Map<String, dynamic>? conflictServerSnapshot,
    bool clearConflict = false,
    String? lastError,
    bool clearError = false,
    DateTime? updatedAt,
  }) {
    return OfflineRecord(
      localId: localId,
      recordType: recordType,
      idempotencyKey: idempotencyKey,
      payload: payload ?? this.payload,
      syncStatus: syncStatus ?? this.syncStatus,
      serverId: serverId ?? this.serverId,
      serverVersion: serverVersion ?? this.serverVersion,
      conflictServerSnapshot: clearConflict
          ? null
          : (conflictServerSnapshot ?? this.conflictServerSnapshot),
      lastError: clearError ? null : (lastError ?? this.lastError),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toDbRow() {
    return <String, Object?>{
      'local_id': localId,
      'record_type': recordType.wireValue,
      'idempotency_key': idempotencyKey,
      'payload_json': jsonEncode(payload),
      'sync_status': syncStatus.wireValue,
      'server_id': serverId,
      'server_version': serverVersion,
      'conflict_server_json': conflictServerSnapshot == null
          ? null
          : jsonEncode(conflictServerSnapshot),
      'last_error': lastError,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory OfflineRecord.fromDbRow(Map<String, Object?> row) {
    final payloadRaw = jsonDecode(row['payload_json']! as String);
    final conflictRaw = row['conflict_server_json'] as String?;
    return OfflineRecord(
      localId: row['local_id']! as String,
      recordType: OfflineRecordType.fromWireValue(
        row['record_type']! as String,
      ),
      idempotencyKey: row['idempotency_key']! as String,
      payload: SmartJson.asMap(payloadRaw, context: 'offline_record'),
      syncStatus: LocalSyncStatus.fromWireValue(row['sync_status']! as String),
      serverId: row['server_id'] as String?,
      serverVersion: row['server_version'] as String?,
      conflictServerSnapshot: conflictRaw == null
          ? null
          : SmartJson.asMap(
              jsonDecode(conflictRaw),
              context: 'conflict_server_snapshot',
            ),
      lastError: row['last_error'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}

/// Structured input for an offline beneficiary registration form.
class OfflineBeneficiaryInput {
  const OfflineBeneficiaryInput({
    required this.fullName,
    required this.familySize,
    required this.shelterCode,
    this.nationalIdLast4,
    this.phoneNumber,
    this.vulnerabilityNotes,
    this.baseVersion,
  });

  final String fullName;
  final int familySize;
  final String shelterCode;
  final String? nationalIdLast4;
  final String? phoneNumber;
  final String? vulnerabilityNotes;
  final String? baseVersion;

  Map<String, dynamic> toPayload() {
    return <String, dynamic>{
      'full_name': fullName.trim(),
      'family_size': familySize,
      'shelter_code': shelterCode.trim(),
      if (nationalIdLast4 != null && nationalIdLast4!.trim().isNotEmpty)
        'national_id_last4': nationalIdLast4!.trim(),
      if (phoneNumber != null && phoneNumber!.trim().isNotEmpty)
        'phone_number': phoneNumber!.trim(),
      if (vulnerabilityNotes != null && vulnerabilityNotes!.trim().isNotEmpty)
        'vulnerability_notes': vulnerabilityNotes!.trim(),
      if (baseVersion != null && baseVersion!.trim().isNotEmpty)
        'base_version': baseVersion!.trim(),
    };
  }
}

/// Structured input for offline humanitarian needs registration.
class OfflineNeedInput {
  const OfflineNeedInput({
    required this.beneficiaryReference,
    required this.category,
    required this.description,
    required this.quantity,
    required this.urgency,
    this.shelterCode,
  });

  final String beneficiaryReference;
  final String category;
  final String description;
  final int quantity;
  final String urgency;
  final String? shelterCode;

  Map<String, dynamic> toPayload() {
    return <String, dynamic>{
      'beneficiary_reference': beneficiaryReference.trim(),
      'category': category.trim(),
      'description': description.trim(),
      'quantity': quantity,
      'urgency': urgency.trim(),
      if (shelterCode != null && shelterCode!.trim().isNotEmpty)
        'shelter_code': shelterCode!.trim(),
    };
  }
}

/// Structured input for offline service requests.
class OfflineServiceRequestInput {
  const OfflineServiceRequestInput({
    required this.beneficiaryReference,
    required this.serviceType,
    required this.details,
    required this.preferredLocationCode,
    this.requestedByRole,
  });

  final String beneficiaryReference;
  final String serviceType;
  final String details;
  final String preferredLocationCode;
  final String? requestedByRole;

  Map<String, dynamic> toPayload() {
    return <String, dynamic>{
      'beneficiary_reference': beneficiaryReference.trim(),
      'service_type': serviceType.trim(),
      'details': details.trim(),
      'preferred_location_code': preferredLocationCode.trim(),
      if (requestedByRole != null && requestedByRole!.trim().isNotEmpty)
        'requested_by_role': requestedByRole!.trim(),
    };
  }
}
