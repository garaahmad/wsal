import 'package:uuid/uuid.dart';

import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/json_parsing.dart';
import '../../offline/storage/offline_store.dart';
import '../models/ocr_document_models.dart';

/// Repository coordinating the AccessBridge Gemini AI Document Intelligence
/// 6-endpoint review workflow.
///
/// SECURITY:
/// - NEVER holds or calls Gemini API keys directly from Flutter.
/// - Requires explicit operator consent before sending documents to backend AI.
/// - NEVER auto-imports extracted records or auto-merges duplicates.
class OcrImportRepository {
  OcrImportRepository({
    required this._apiClient,
    required this._offlineStore,
    Uuid? uuid,
    this.maxUploadBytes = 15 * 1024 * 1024,
  }) : _uuid = uuid ?? const Uuid();

  static const Set<String> allowedMimeTypes = <String>{
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
    'image/heic',
    'image/heif',
    'application/pdf',
  };

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final Uuid _uuid;
  final int maxUploadBytes;

  /// Uploads an image or PDF to `POST /api/v1/ocr/extract` after validating
  /// consent, file type, and file size.
  Future<OcrJobExtractionResult> uploadAndExtract(
    PickedDocument document, {
    required bool consentConfirmed,
    String? documentHint,
  }) async {
    if (!consentConfirmed) {
      throw const SmartValidationException(
        message:
            'Explicit consent must be confirmed before uploading sensitive documents for Gemini AI extraction.',
      );
    }
    _validateDocument(document);

    final response = await _apiClient.postMultipart(
      SmartEndpoints.ocrExtract,
      file: SmartUploadFile(
        fieldName: 'document',
        fileName: document.fileName,
        mimeType: document.mimeType,
        filePath: document.filePath,
        bytes: document.bytes,
      ),
      fields: <String, String>{
        'consent_confirmed': 'true',
        if (documentHint != null && documentHint.trim().isNotEmpty)
          'document_hint': documentHint.trim(),
      },
      idempotencyKey: _uuid.v4(),
    );

    final map = response.requireJsonMap();
    final result = OcrJobExtractionResult.fromExtractResponse(
      map,
      fallbackFileName: document.fileName,
    );

    if (result.allDuplicateWarnings.isNotEmpty) {
      await _offlineStore.upsertDuplicateWarnings(result.allDuplicateWarnings);
    }

    return result;
  }

  /// Polls or refreshes job status from `GET /api/v1/ocr/jobs/{job_id}`.
  Future<OcrJobExtractionResult> fetchJob(String jobId) async {
    final jobResp = await _apiClient.get(SmartEndpoints.ocrJob(jobId));
    final jobMap = jobResp.requireJsonMap();
    final records = await fetchJobRecords(jobId);
    final summary = OcrJobExtractionResult.fromExtractResponse(
      jobMap,
      fallbackFileName: SmartJson.optionalString(jobMap, 'file_name') ?? '',
    );
    return summary.copyWith(records: records);
  }

  /// Fetches extracted review records from `GET /api/v1/ocr/jobs/{job_id}/records`.
  Future<List<OcrExtractedRecord>> fetchJobRecords(String jobId) async {
    final response = await _apiClient.get(SmartEndpoints.ocrJobRecords(jobId));
    final rawList = response.requireJsonList(listKey: 'records');
    final records = rawList
        .map(
          (item) => OcrExtractedRecord.fromBackendJson(
            SmartJson.asMap(item, context: 'ocr_extracted_record'),
          ),
        )
        .toList(growable: false);
    final warnings = records
        .expand((r) => r.duplicateWarnings)
        .toList(growable: false);
    if (warnings.isNotEmpty) {
      await _offlineStore.upsertDuplicateWarnings(warnings);
    }
    return records;
  }

  /// Saves human corrections to a single extracted record via
  /// `PATCH /api/v1/ocr/jobs/{job_id}/records/{record_id}` and receives fresh
  /// duplicate detection results from the backend.
  Future<OcrExtractedRecord> updateExtractedRecord({
    required String jobId,
    required String recordId,
    required Map<String, dynamic> fields,
    bool markVerified = true,
    bool excludeFromImport = false,
    String? humanNotes,
  }) async {
    final response = await _apiClient.patch(
      SmartEndpoints.ocrJobRecord(jobId, recordId),
      body: <String, dynamic>{
        'fields': fields,
        'mark_verified': markVerified,
        'exclude_from_import': excludeFromImport,
        if (humanNotes != null && humanNotes.trim().isNotEmpty)
          'human_notes': humanNotes.trim(),
      },
      idempotencyKey: _uuid.v4(),
    );

    final updated = OcrExtractedRecord.fromBackendJson(
      response.requireJsonMap(),
    );
    if (updated.duplicateWarnings.isNotEmpty) {
      await _offlineStore.upsertDuplicateWarnings(updated.duplicateWarnings);
    }
    return updated;
  }

  /// Approves and transactionally imports reviewed records via
  /// `POST /api/v1/ocr/jobs/{job_id}/approve`.
  ///
  /// Strictly rejects unapproved imports and unacknowledged duplicate warnings.
  Future<OcrJobApprovalResult> approveJobImport({
    required OcrJobExtractionResult job,
    required bool humanApproved,
    bool duplicateWarningsAcknowledged = false,
    List<String>? recordIds,
    String? reviewerNotes,
  }) async {
    if (!humanApproved) {
      throw const SmartValidationException(
        message:
            'Unreviewed OCR records cannot be imported automatically. Confirm human review and approval first.',
      );
    }

    final activeRecords = job.records
        .where(
          (r) =>
              !r.isExcluded &&
              (recordIds == null || recordIds.contains(r.recordId)),
        )
        .toList(growable: false);

    if (activeRecords.isEmpty) {
      throw const SmartValidationException(
        message: 'Select at least one extracted record to import.',
      );
    }

    final hasDuplicates = activeRecords.any(
      (r) => r.duplicateWarnings.isNotEmpty,
    );
    if (hasDuplicates && !duplicateWarningsAcknowledged) {
      throw const SmartValidationException(
        message:
            'Duplicate warnings must be explicitly acknowledged before approving import (records are never auto-merged).',
      );
    }

    final response = await _apiClient.post(
      SmartEndpoints.ocrJobApprove(job.jobId),
      body: <String, dynamic>{
        'human_approved': true,
        'duplicate_warnings_acknowledged': duplicateWarningsAcknowledged,
        'record_ids': ?recordIds,
        if (reviewerNotes != null && reviewerNotes.trim().isNotEmpty)
          'reviewer_notes': reviewerNotes.trim(),
      },
      idempotencyKey: _uuid.v4(),
    );

    return OcrJobApprovalResult.fromBackendJson(response.requireJsonMap());
  }

  /// Cancels an unapproved OCR job and purges its temporary uploaded file via
  /// `POST /api/v1/ocr/jobs/{job_id}/cancel`.
  Future<OcrJobCancelResult> cancelJob(String jobId) async {
    final response = await _apiClient.post(
      SmartEndpoints.ocrJobCancel(jobId),
      idempotencyKey: _uuid.v4(),
    );
    return OcrJobCancelResult.fromBackendJson(response.requireJsonMap());
  }

  void _validateDocument(PickedDocument document) {
    final normalizedMime = document.mimeType.trim().toLowerCase();
    if (!allowedMimeTypes.contains(normalizedMime)) {
      throw SmartValidationException(
        message:
            'Unsupported document format "$normalizedMime". Upload a JPEG, PNG, WEBP, HEIC, or PDF file.',
      );
    }
    if (document.sizeBytes <= 0) {
      throw const SmartValidationException(
        message: 'Selected document is empty and cannot be uploaded for OCR.',
      );
    }
    if (document.sizeBytes > maxUploadBytes) {
      throw SmartValidationException(
        message:
            'Selected document exceeds maximum upload limit of ${(maxUploadBytes / (1024 * 1024)).round()} MB.',
      );
    }
    if (document.filePath == null && document.bytes == null) {
      throw const SmartValidationException(
        message: 'Selected document has no readable content.',
      );
    }
  }
}
