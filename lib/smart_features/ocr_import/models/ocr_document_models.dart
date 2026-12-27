import 'dart:typed_data';

import '../../core/utils/json_parsing.dart';
import '../../duplicate_detection/models/duplicate_warning.dart';

/// Source from which an OCR document was acquired on Android.
enum DocumentPickSource {
  galleryImage('gallery_image'),
  cameraCapture('camera_capture'),
  pdfFile('pdf_file');

  const DocumentPickSource(this.wireValue);
  final String wireValue;
}

/// Supported AccessBridge humanitarian document types classified by Gemini.
enum OcrDocumentType {
  familyRegistrationList('family_registration_list', 'Family Registration List'),
  humanitarianAidDistributionList(
    'humanitarian_aid_distribution_list',
    'Aid Distribution List',
  ),
  shelterPopulationRecord(
    'shelter_population_record',
    'Shelter Population Record',
  ),
  medicalAccessibilityNeedsList(
    'medical_accessibility_needs_list',
    'Medical & Accessibility Needs',
  ),
  educationalServiceRecord(
    'educational_service_record',
    'Educational Service Record',
  ),
  legalAssistanceRecord('legal_assistance_record', 'Legal Assistance Record'),
  organizationSpreadsheetPdf(
    'organization_spreadsheet_pdf',
    'Organization Spreadsheet PDF',
  ),
  scannedArabicDocument('scanned_arabic_document', 'Scanned Arabic Document'),
  englishDocument('english_document', 'English Document'),
  unknown('unknown', 'Unclassified Document');

  const OcrDocumentType(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static OcrDocumentType fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return values.firstWhere(
      (value) => value.wireValue == normalized,
      orElse: () => OcrDocumentType.unknown,
    );
  }
}

/// Lifecycle state of a backend Gemini OCR extraction job.
enum OcrJobStatus {
  queued('queued'),
  processing('processing'),
  pendingReview('pending_review'),
  approved('approved'),
  cancelled('cancelled'),
  failed('failed');

  const OcrJobStatus(this.wireValue);
  final String wireValue;

  static OcrJobStatus fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return values.firstWhere(
      (value) => value.wireValue == normalized,
      orElse: () => OcrJobStatus.pendingReview,
    );
  }
}

/// Human verification status for a single extracted record.
enum OcrRecordVerificationState {
  unverifiedModelOutput('unverified_model_output', 'AI Estimate (Unverified)'),
  humanEditedUnverified('human_edited_unverified', 'Edited (Unverified)'),
  humanVerified('human_verified', 'Human Verified'),
  imported('imported', 'Imported'),
  excluded('excluded', 'Excluded');

  const OcrRecordVerificationState(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static OcrRecordVerificationState fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return values.firstWhere(
      (value) => value.wireValue == normalized,
      orElse: () => OcrRecordVerificationState.unverifiedModelOutput,
    );
  }
}

/// Locally selected image or PDF awaiting backend Gemini extraction.
class PickedDocument {
  const PickedDocument({
    required this.fileName,
    required this.mimeType,
    required this.source,
    required this.sizeBytes,
    this.filePath,
    this.bytes,
  });

  final String fileName;
  final String mimeType;
  final DocumentPickSource source;
  final int sizeBytes;
  final String? filePath;
  final Uint8List? bytes;

  bool get isPdf =>
      mimeType.toLowerCase() == 'application/pdf' ||
      fileName.toLowerCase().endsWith('.pdf');
}

/// Canonical 10 structured humanitarian fields extracted by Gemini.
///
/// Missing or unreadable fields remain `null` (never guessed). Arabic names
/// and text are preserved verbatim.
class OcrRecordFields {
  const OcrRecordFields({
    this.fullName,
    this.beneficiaryReference,
    this.familySize,
    this.shelter,
    this.phoneNumber,
    this.needCategory,
    this.aidCategory,
    this.aidDeliveryDate,
    this.organizationName,
    this.recordStatus,
  });

  static const List<String> canonicalKeys = <String>[
    'full_name',
    'beneficiary_reference',
    'family_size',
    'shelter',
    'phone_number',
    'need_category',
    'aid_category',
    'aid_delivery_date',
    'organization_name',
    'record_status',
  ];

  static const Map<String, String> fieldLabels = <String, String>{
    'full_name': 'Full Name',
    'beneficiary_reference': 'Beneficiary Reference',
    'family_size': 'Family Size',
    'shelter': 'Shelter',
    'phone_number': 'Phone Number',
    'need_category': 'Need Category',
    'aid_category': 'Aid Category',
    'aid_delivery_date': 'Aid Delivery Date (YYYY-MM-DD)',
    'organization_name': 'Organization Name',
    'record_status': 'Record Status',
  };

  final String? fullName;
  final String? beneficiaryReference;
  final int? familySize;
  final String? shelter;
  final String? phoneNumber;
  final String? needCategory;
  final String? aidCategory;
  final String? aidDeliveryDate;
  final String? organizationName;
  final String? recordStatus;

  Map<String, String> toDisplayStringMap() {
    return <String, String>{
      'full_name': fullName ?? '',
      'beneficiary_reference': beneficiaryReference ?? '',
      'family_size': familySize?.toString() ?? '',
      'shelter': shelter ?? '',
      'phone_number': phoneNumber ?? '',
      'need_category': needCategory ?? '',
      'aid_category': aidCategory ?? '',
      'aid_delivery_date': aidDeliveryDate ?? '',
      'organization_name': organizationName ?? '',
      'record_status': recordStatus ?? '',
    };
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'full_name': fullName,
      'beneficiary_reference': beneficiaryReference,
      'family_size': familySize,
      'shelter': shelter,
      'phone_number': phoneNumber,
      'need_category': needCategory,
      'aid_category': aidCategory,
      'aid_delivery_date': aidDeliveryDate,
      'organization_name': organizationName,
      'record_status': recordStatus,
    };
  }

  factory OcrRecordFields.fromJson(Map<String, dynamic> json) {
    final rawSize = json['family_size'];
    int? parsedSize;
    if (rawSize is int) {
      parsedSize = rawSize;
    } else if (rawSize is num) {
      parsedSize = rawSize.toInt();
    } else if (rawSize is String && rawSize.trim().isNotEmpty) {
      parsedSize = int.tryParse(rawSize.trim());
    }

    return OcrRecordFields(
      fullName: SmartJson.optionalString(json, 'full_name'),
      beneficiaryReference: SmartJson.optionalString(
        json,
        'beneficiary_reference',
      ),
      familySize: parsedSize,
      shelter: SmartJson.optionalString(json, 'shelter'),
      phoneNumber: SmartJson.optionalString(json, 'phone_number'),
      needCategory: SmartJson.optionalString(json, 'need_category'),
      aidCategory: SmartJson.optionalString(json, 'aid_category'),
      aidDeliveryDate: SmartJson.optionalString(json, 'aid_delivery_date'),
      organizationName: SmartJson.optionalString(json, 'organization_name'),
      recordStatus: SmartJson.optionalString(json, 'record_status'),
    );
  }
}

/// Single extracted record from a Gemini Document Intelligence job.
class OcrExtractedRecord {
  const OcrExtractedRecord({
    required this.recordId,
    required this.jobId,
    required this.sourcePage,
    required this.fields,
    required this.fieldConfidence,
    required this.missingFields,
    required this.ambiguousFields,
    required this.extractionWarnings,
    required this.verificationState,
    required this.verifiedFields,
    required this.duplicateWarnings,
    this.sourceRow,
    this.humanNotes,
  });

  final String recordId;
  final String jobId;
  final int sourcePage;
  final int? sourceRow;
  final OcrRecordFields fields;
  final Map<String, double> fieldConfidence;
  final List<String> missingFields;
  final List<String> ambiguousFields;
  final List<String> extractionWarnings;
  final OcrRecordVerificationState verificationState;
  final List<String> verifiedFields;
  final List<DuplicateWarning> duplicateWarnings;
  final String? humanNotes;

  /// Model confidence scores are strictly AI estimates, never verified facts.
  bool get confidenceIsVerifiedFact => false;

  bool get isExcluded =>
      verificationState == OcrRecordVerificationState.excluded;

  factory OcrExtractedRecord.fromBackendJson(Map<String, dynamic> json) {
    final fieldsRaw = SmartJson.asMap(
      json['fields'],
      context: 'ocr_record_fields',
    );
    final rawConfidence = json['field_confidence'];
    final confidence = <String, double>{};
    if (rawConfidence is Map) {
      for (final entry in rawConfidence.entries) {
        final rawVal = entry.value;
        if (rawVal is num) {
          confidence[entry.key.toString()] = rawVal.toDouble().clamp(0.0, 1.0);
        }
      }
    }

    final duplicatesRaw = json['duplicate_warnings'];
    final duplicates = <DuplicateWarning>[];
    if (duplicatesRaw is List) {
      for (final item in duplicatesRaw) {
        final map = SmartJson.asMap(item, context: 'ocr_duplicate_warning');
        duplicates.add(_parseBackendDuplicateWarning(map));
      }
    }

    return OcrExtractedRecord(
      recordId: SmartJson.requireString(
        json,
        'record_id',
        aliases: const ['id'],
        context: 'ocr_extracted_record',
      ),
      jobId: SmartJson.optionalString(json, 'job_id') ?? '',
      sourcePage: SmartJson.optionalInt(json, 'source_page', fallback: 1),
      sourceRow: json['source_row'] == null
          ? null
          : SmartJson.optionalInt(json, 'source_row'),
      fields: OcrRecordFields.fromJson(fieldsRaw),
      fieldConfidence: confidence,
      missingFields: SmartJson.optionalStringList(json, 'missing_fields'),
      ambiguousFields: SmartJson.optionalStringList(json, 'ambiguous_fields'),
      extractionWarnings: SmartJson.optionalStringList(
        json,
        'extraction_warnings',
      ),
      verificationState: OcrRecordVerificationState.fromWireValue(
        SmartJson.optionalString(json, 'verification_state'),
      ),
      verifiedFields: SmartJson.optionalStringList(json, 'verified_fields'),
      duplicateWarnings: duplicates,
      humanNotes: SmartJson.optionalString(json, 'human_notes'),
    );
  }

  static DuplicateWarning _parseBackendDuplicateWarning(
    Map<String, dynamic> map,
  ) {
    // Supports both flat Gemini OCR DuplicateWarningSchema and generic DuplicateWarning.
    if (map.containsKey('matching_records') || map.containsKey('matches')) {
      return DuplicateWarning.fromJson(map);
    }
    final reason = SmartJson.optionalString(map, 'reason') ?? 'similar_name';
    final warningType = reason == 'potential_duplicate_aid'
        ? DuplicateWarningType.repeatedAid
        : DuplicateWarningType.duplicateBeneficiary;
    final score = SmartJson.optionalDouble(map, 'match_score').clamp(0.0, 1.0);
    final now = DateTime.now().toUtc();
    return DuplicateWarning(
      id:
          SmartJson.optionalString(map, 'warning_id', aliases: const ['id']) ??
          'dup-${now.microsecondsSinceEpoch}',
      warningType: warningType,
      reviewStatus: DuplicateReviewStatus.pendingReview,
      confidence: score,
      summary:
          SmartJson.optionalString(map, 'summary') ??
          'Potential duplicate record detected. Manual verification required.',
      sourceRecord: const <String, dynamic>{},
      matchingRecords: <DuplicateMatchDetail>[
        DuplicateMatchDetail(
          recordId:
              SmartJson.optionalString(map, 'existing_record_id') ?? 'unknown',
          recordType: warningType == DuplicateWarningType.repeatedAid
              ? 'aid_delivery'
              : 'beneficiary',
          displayName:
              SmartJson.optionalString(map, 'existing_display_name') ??
              SmartJson.optionalString(map, 'existing_beneficiary_reference') ??
              'Existing AccessBridge Record',
          matchedFields: SmartJson.optionalStringList(map, 'matched_fields'),
          matchScore: score,
          shelterOrOrganization: SmartJson.optionalString(
            map,
            'existing_shelter',
          ),
          aidType: SmartJson.optionalString(map, 'existing_aid_category'),
          lastAidDate: SmartJson.optionalDateTime(
            map,
            'existing_aid_delivery_date',
          ),
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
  }
}

/// Complete Gemini extraction job summary + extracted records awaiting review.
class OcrJobExtractionResult {
  const OcrJobExtractionResult({
    required this.jobId,
    required this.status,
    required this.documentType,
    required this.fileName,
    required this.modelUsed,
    required this.fieldConfidence,
    required this.missingFields,
    required this.ambiguousFields,
    required this.extractionWarnings,
    required this.sourcePage,
    required this.records,
    required this.confidenceDisclaimer,
    this.sourceRow,
    this.documentPurged = false,
  });

  static const String defaultDisclaimer =
      'Model confidence scores are AI estimates only and do NOT represent verified facts. Human review and explicit approval are mandatory before import.';

  final String jobId;
  final OcrJobStatus status;
  final OcrDocumentType documentType;
  final String fileName;
  final String modelUsed;
  final Map<String, double> fieldConfidence;
  final List<String> missingFields;
  final List<String> ambiguousFields;
  final List<String> extractionWarnings;
  final int sourcePage;
  final int? sourceRow;
  final List<OcrExtractedRecord> records;
  final String confidenceDisclaimer;
  final bool documentPurged;

  /// Explicitly always `false` — extracted records are never auto-imported.
  bool get autoImported => false;

  List<DuplicateWarning> get allDuplicateWarnings => records
      .where((r) => !r.isExcluded)
      .expand((r) => r.duplicateWarnings)
      .toList(growable: false);

  OcrJobExtractionResult copyWith({
    OcrJobStatus? status,
    List<OcrExtractedRecord>? records,
    bool? documentPurged,
  }) {
    return OcrJobExtractionResult(
      jobId: jobId,
      status: status ?? this.status,
      documentType: documentType,
      fileName: fileName,
      modelUsed: modelUsed,
      fieldConfidence: fieldConfidence,
      missingFields: missingFields,
      ambiguousFields: ambiguousFields,
      extractionWarnings: extractionWarnings,
      sourcePage: sourcePage,
      sourceRow: sourceRow,
      records: records ?? this.records,
      confidenceDisclaimer: confidenceDisclaimer,
      documentPurged: documentPurged ?? this.documentPurged,
    );
  }

  factory OcrJobExtractionResult.fromExtractResponse(
    Map<String, dynamic> json, {
    required String fallbackFileName,
  }) {
    final jobMap = json['job'] is Map
        ? SmartJson.asMap(json['job'], context: 'ocr_job')
        : json;
    final rawRecords = json['extracted_records'] ?? json['records'];
    final records = rawRecords is List
        ? rawRecords
              .map(
                (item) => OcrExtractedRecord.fromBackendJson(
                  SmartJson.asMap(item, context: 'ocr_extracted_record'),
                ),
              )
              .toList(growable: false)
        : const <OcrExtractedRecord>[];

    final rawConf = jobMap['field_confidence'];
    final confidence = <String, double>{};
    if (rawConf is Map) {
      for (final entry in rawConf.entries) {
        if (entry.value is num) {
          confidence[entry.key.toString()] = (entry.value as num)
              .toDouble()
              .clamp(0.0, 1.0);
        }
      }
    }

    return OcrJobExtractionResult(
      jobId: SmartJson.requireString(
        jobMap,
        'job_id',
        aliases: const ['extraction_id', 'id'],
        context: 'ocr_job',
      ),
      status: OcrJobStatus.fromWireValue(
        SmartJson.optionalString(jobMap, 'status'),
      ),
      documentType: OcrDocumentType.fromWireValue(
        SmartJson.optionalString(jobMap, 'document_type'),
      ),
      fileName:
          SmartJson.optionalString(jobMap, 'file_name') ?? fallbackFileName,
      modelUsed:
          SmartJson.optionalString(jobMap, 'model_used') ?? 'gemini-backend',
      fieldConfidence: confidence,
      missingFields: SmartJson.optionalStringList(jobMap, 'missing_fields'),
      ambiguousFields: SmartJson.optionalStringList(jobMap, 'ambiguous_fields'),
      extractionWarnings: SmartJson.optionalStringList(
        jobMap,
        'extraction_warnings',
      ),
      sourcePage: SmartJson.optionalInt(jobMap, 'source_page', fallback: 1),
      sourceRow: jobMap['source_row'] == null
          ? null
          : SmartJson.optionalInt(jobMap, 'source_row'),
      records: records,
      confidenceDisclaimer:
          SmartJson.optionalString(jobMap, 'confidence_disclaimer') ??
          defaultDisclaimer,
      documentPurged: SmartJson.optionalBool(jobMap, 'document_purged'),
    );
  }
}

/// Transactional import confirmation from POST /api/v1/ocr/jobs/{job_id}/approve.
class OcrJobApprovalResult {
  const OcrJobApprovalResult({
    required this.jobId,
    required this.status,
    required this.importedCount,
    required this.importedRecordIds,
    required this.skippedRecordIds,
    required this.documentPurged,
  });

  final String jobId;
  final OcrJobStatus status;
  final int importedCount;
  final List<String> importedRecordIds;
  final List<String> skippedRecordIds;
  final bool documentPurged;

  int get autoMergedCount => 0;

  factory OcrJobApprovalResult.fromBackendJson(Map<String, dynamic> json) {
    return OcrJobApprovalResult(
      jobId: SmartJson.requireString(
        json,
        'job_id',
        context: 'ocr_job_approval',
      ),
      status: OcrJobStatus.fromWireValue(
        SmartJson.optionalString(json, 'status'),
      ),
      importedCount: SmartJson.optionalInt(json, 'imported_count'),
      importedRecordIds: SmartJson.optionalStringList(
        json,
        'imported_record_ids',
      ),
      skippedRecordIds: SmartJson.optionalStringList(
        json,
        'skipped_record_ids',
      ),
      documentPurged: SmartJson.optionalBool(json, 'document_purged'),
    );
  }
}

/// Cancellation confirmation from POST /api/v1/ocr/jobs/{job_id}/cancel.
class OcrJobCancelResult {
  const OcrJobCancelResult({
    required this.jobId,
    required this.status,
    required this.documentPurged,
  });

  final String jobId;
  final OcrJobStatus status;
  final bool documentPurged;

  factory OcrJobCancelResult.fromBackendJson(Map<String, dynamic> json) {
    return OcrJobCancelResult(
      jobId: SmartJson.requireString(
        json,
        'job_id',
        context: 'ocr_job_cancel',
      ),
      status: OcrJobStatus.fromWireValue(
        SmartJson.optionalString(json, 'status'),
      ),
      documentPurged: SmartJson.optionalBool(json, 'document_purged'),
    );
  }
}
