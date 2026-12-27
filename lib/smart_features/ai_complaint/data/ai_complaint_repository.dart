import 'package:uuid/uuid.dart';

import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../offline/models/offline_record.dart';
import '../../offline/models/sync_queue_item.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../models/complaint_draft.dart';

/// Repository coordinating backend AI complaint formatting and approved submission.
///
/// SECURITY: No AI provider SDK or API key is ever stored in Flutter. All AI
/// prompt execution happens exclusively behind [SmartEndpoints.aiFormatComplaint].
class AiComplaintRepository {
  AiComplaintRepository({
    required this._apiClient,
    required this._offlineStore,
    required this._connectivity,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final ConnectivityMonitor _connectivity;
  final Uuid _uuid;

  /// Sends a beneficiary's free-text problem description (Palestinian Arabic or
  /// English) to the backend AI formatter and returns an unapproved draft.
  Future<ComplaintDraft> formatComplaint({
    required String rawDescription,
    String? preferredLanguageCode,
  }) async {
    final trimmed = rawDescription.trim();
    if (trimmed.length < 10) {
      throw const SmartValidationException(
        message:
            'Please provide at least 10 characters describing the issue in Arabic or English.',
      );
    }

    final language =
        preferredLanguageCode ?? ArabicTextUtils.detectLanguageCode(trimmed);

    final response = await _apiClient.post(
      SmartEndpoints.aiFormatComplaint,
      body: <String, dynamic>{
        'text': trimmed,
        'language': language,
        'strict_facts_only': true,
        'no_eligibility_determination': true,
      },
    );

    final map = response.requireJsonMap();
    return ComplaintDraft.fromBackendJson(map, sourceText: trimmed);
  }

  /// Submits a complaint draft ONLY after explicit user review & approval.
  ///
  /// When offline (or if a transient network error occurs), persists the
  /// approved complaint durably in SQLite so the beneficiary's submission is
  /// never lost and syncs later with an idempotency key.
  Future<ComplaintSubmissionResult> submitApprovedComplaint(
    ComplaintDraft draft, {
    String? idempotencyKey,
  }) async {
    if (!draft.isUserApproved) {
      throw const SmartValidationException(
        message:
            'Complaint draft must be explicitly reviewed and approved by the user before submission.',
      );
    }
    if (!draft.isReadyForSubmission) {
      throw const SmartValidationException(
        message: 'All required complaint fields must be filled before submitting.',
      );
    }

    final effectiveKey = (idempotencyKey != null &&
            idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _uuid.v4();
    final payload = draft.toSubmissionPayload();

    final online = await _connectivity.isOnline();
    if (!online) {
      final record = await _offlineStore.saveOfflineRecordAndEnqueue(
        recordType: OfflineRecordType.complaint,
        operationType: SyncOperationType.submitComplaint,
        endpoint: SmartEndpoints.complaints,
        httpMethod: 'POST',
        payload: payload,
        idempotencyKey: effectiveKey,
      );
      return ComplaintSubmissionResult(
        submittedOnline: false,
        referenceId: record.localId,
        idempotencyKey: effectiveKey,
        message: 'Offline: approved complaint saved locally and queued for sync.',
      );
    }

    try {
      final response = await _apiClient.post(
        SmartEndpoints.complaints,
        body: payload,
        idempotencyKey: effectiveKey,
      );
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : const <String, dynamic>{};
      final id =
          body['id']?.toString() ??
          (body['data'] is Map ? (body['data'] as Map)['id']?.toString() : null) ??
          effectiveKey;
      return ComplaintSubmissionResult(
        submittedOnline: true,
        referenceId: id,
        idempotencyKey: effectiveKey,
        message: 'Complaint submitted successfully.',
      );
    } on SmartNetworkException {
      final record = await _offlineStore.saveOfflineRecordAndEnqueue(
        recordType: OfflineRecordType.complaint,
        operationType: SyncOperationType.submitComplaint,
        endpoint: SmartEndpoints.complaints,
        httpMethod: 'POST',
        payload: payload,
        idempotencyKey: effectiveKey,
      );
      return ComplaintSubmissionResult(
        submittedOnline: false,
        referenceId: record.localId,
        idempotencyKey: effectiveKey,
        message:
            'Connection dropped; approved complaint preserved locally and queued for retry.',
      );
    }
  }
}
