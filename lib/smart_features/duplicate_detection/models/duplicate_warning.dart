import 'dart:convert';

import '../../core/utils/json_parsing.dart';

/// Category of potential duplication detected by the AccessBridge backend.
enum DuplicateWarningType {
  duplicateBeneficiary('duplicate_beneficiary'),
  repeatedAid('repeated_aid');

  const DuplicateWarningType(this.wireValue);
  final String wireValue;

  static DuplicateWarningType fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    return switch (normalized) {
      'repeated_aid' || 'duplicate_aid' || 'aid_duplication' =>
        DuplicateWarningType.repeatedAid,
      _ => DuplicateWarningType.duplicateBeneficiary,
    };
  }
}

/// Human-in-the-loop review state for a duplicate warning.
///
/// NOTE: Records are NEVER automatically merged.
enum DuplicateReviewStatus {
  pendingReview('pending_review'),
  flaggedDuplicate('flagged_duplicate'),
  confirmedDistinct('confirmed_distinct'),
  escalated('escalated');

  const DuplicateReviewStatus(this.wireValue);
  final String wireValue;

  String get displayLabel => switch (this) {
    DuplicateReviewStatus.pendingReview => 'Pending Review',
    DuplicateReviewStatus.flaggedDuplicate => 'Flagged as Duplicate (Hold)',
    DuplicateReviewStatus.confirmedDistinct => 'Confirmed Distinct Record',
    DuplicateReviewStatus.escalated => 'Escalated to Supervisor',
  };

  static DuplicateReviewStatus fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    return values.firstWhere(
      (value) => value.wireValue == normalized,
      orElse: () => DuplicateReviewStatus.pendingReview,
    );
  }
}

/// Single existing record matched by the backend duplicate detection engine.
class DuplicateMatchDetail {
  const DuplicateMatchDetail({
    required this.recordId,
    required this.recordType,
    required this.displayName,
    required this.matchedFields,
    required this.matchScore,
    this.shelterOrOrganization,
    this.lastAidDate,
    this.aidType,
    this.details = const <String, dynamic>{},
  });

  final String recordId;
  final String recordType;
  final String displayName;
  final List<String> matchedFields;
  final double matchScore;
  final String? shelterOrOrganization;
  final DateTime? lastAidDate;
  final String? aidType;
  final Map<String, dynamic> details;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'record_id': recordId,
      'record_type': recordType,
      'display_name': displayName,
      'matched_fields': matchedFields,
      'match_score': matchScore,
      if (shelterOrOrganization != null)
        'shelter_or_organization': shelterOrOrganization,
      if (lastAidDate != null)
        'last_aid_date': lastAidDate!.toUtc().toIso8601String(),
      if (aidType != null) 'aid_type': aidType,
      'details': details,
    };
  }

  factory DuplicateMatchDetail.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    return DuplicateMatchDetail(
      recordId: SmartJson.requireString(
        json,
        'record_id',
        aliases: const ['id', 'matched_record_id'],
        context: 'duplicate_match_detail',
      ),
      recordType:
          SmartJson.optionalString(
            json,
            'record_type',
            aliases: const ['type'],
          ) ??
          'beneficiary',
      displayName:
          SmartJson.optionalString(
            json,
            'display_name',
            aliases: const ['full_name', 'name', 'title'],
          ) ??
          'Matched Record',
      matchedFields: SmartJson.optionalStringList(
        json,
        'matched_fields',
        aliases: const ['matching_fields', 'reasons'],
      ),
      matchScore: SmartJson.optionalDouble(
        json,
        'match_score',
        aliases: const ['confidence', 'score'],
      ).clamp(0.0, 1.0),
      shelterOrOrganization: SmartJson.optionalString(
        json,
        'shelter_or_organization',
        aliases: const ['shelter_name', 'organization_name', 'location'],
      ),
      lastAidDate: SmartJson.optionalDateTime(
        json,
        'last_aid_date',
        aliases: const ['delivered_at', 'aid_date'],
      ),
      aidType: SmartJson.optionalString(
        json,
        'aid_type',
        aliases: const ['assistance_type'],
      ),
      details: rawDetails is Map
          ? Map<String, dynamic>.from(rawDetails)
          : const <String, dynamic>{},
    );
  }
}

/// Backend duplicate warning requiring human review (never auto-merged).
class DuplicateWarning {
  const DuplicateWarning({
    required this.id,
    required this.warningType,
    required this.reviewStatus,
    required this.confidence,
    required this.summary,
    required this.sourceRecord,
    required this.matchingRecords,
    required this.createdAt,
    required this.updatedAt,
    this.reviewNotes,
  });

  final String id;
  final DuplicateWarningType warningType;
  final DuplicateReviewStatus reviewStatus;
  final double confidence;
  final String summary;
  final Map<String, dynamic> sourceRecord;
  final List<DuplicateMatchDetail> matchingRecords;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? reviewNotes;

  /// Guardrail property enforcing the AccessBridge human-review policy.
  bool get autoMergeAllowed => false;

  DuplicateWarning copyWith({
    DuplicateReviewStatus? reviewStatus,
    String? reviewNotes,
    DateTime? updatedAt,
  }) {
    return DuplicateWarning(
      id: id,
      warningType: warningType,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      confidence: confidence,
      summary: summary,
      sourceRecord: sourceRecord,
      matchingRecords: matchingRecords,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      reviewNotes: reviewNotes ?? this.reviewNotes,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'warning_type': warningType.wireValue,
      'review_status': reviewStatus.wireValue,
      'confidence': confidence,
      'summary': summary,
      'source_record': sourceRecord,
      'matching_records': matchingRecords.map((m) => m.toJson()).toList(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      if (reviewNotes != null) 'review_notes': reviewNotes,
    };
  }

  Map<String, Object?> toDbRow() {
    return <String, Object?>{
      'id': id,
      'warning_type': warningType.wireValue,
      'review_status': reviewStatus.wireValue,
      'confidence': confidence,
      'summary': summary,
      'source_record_json': jsonEncode(sourceRecord),
      'matching_records_json': jsonEncode(
        matchingRecords.map((m) => m.toJson()).toList(),
      ),
      'review_notes': reviewNotes,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory DuplicateWarning.fromDbRow(Map<String, Object?> row) {
    final sourceMap = SmartJson.asMap(
      jsonDecode(row['source_record_json']! as String),
      context: 'duplicate_source_record',
    );
    final matchesRaw = SmartJson.asMapList(
      jsonDecode(row['matching_records_json']! as String),
      context: 'duplicate_matching_records',
    );
    return DuplicateWarning(
      id: row['id']! as String,
      warningType: DuplicateWarningType.fromWireValue(
        row['warning_type']! as String,
      ),
      reviewStatus: DuplicateReviewStatus.fromWireValue(
        row['review_status']! as String,
      ),
      confidence: ((row['confidence'] as num?) ?? 0).toDouble().clamp(0.0, 1.0),
      summary: row['summary']! as String,
      sourceRecord: sourceMap,
      matchingRecords: matchesRaw
          .map(DuplicateMatchDetail.fromJson)
          .toList(growable: false),
      reviewNotes: row['review_notes'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }

  factory DuplicateWarning.fromJson(Map<String, dynamic> json) {
    final id =
        SmartJson.optionalString(json, 'id', aliases: const ['warning_id']) ??
        'dup-${DateTime.now().microsecondsSinceEpoch}';
    final warningType = DuplicateWarningType.fromWireValue(
      SmartJson.optionalString(
            json,
            'warning_type',
            aliases: const ['type', 'category'],
          ) ??
          'duplicate_beneficiary',
    );
    final reviewStatus = DuplicateReviewStatus.fromWireValue(
      SmartJson.optionalString(
            json,
            'review_status',
            aliases: const ['status'],
          ) ??
          'pending_review',
    );
    final sourceRaw = json['source_record'] ?? json['candidate_record'];
    final matchesRaw =
        json['matching_records'] ?? json['matches'] ?? const <dynamic>[];
    final matches = matchesRaw is List
        ? matchesRaw
              .map(
                (item) => DuplicateMatchDetail.fromJson(
                  SmartJson.asMap(item, context: 'duplicate_match'),
                ),
              )
              .toList(growable: false)
        : const <DuplicateMatchDetail>[];
    final now = DateTime.now().toUtc();
    return DuplicateWarning(
      id: id,
      warningType: warningType,
      reviewStatus: reviewStatus,
      confidence: SmartJson.optionalDouble(
        json,
        'confidence',
        aliases: const ['score', 'match_score'],
        fallback: matches.isEmpty ? 0.0 : matches.first.matchScore,
      ).clamp(0.0, 1.0),
      summary:
          SmartJson.optionalString(
            json,
            'summary',
            aliases: const ['message', 'reason'],
          ) ??
          (warningType == DuplicateWarningType.repeatedAid
              ? 'Potential repeated humanitarian aid detected.'
              : 'Possible duplicate beneficiary record detected.'),
      sourceRecord: sourceRaw is Map
          ? Map<String, dynamic>.from(sourceRaw)
          : const <String, dynamic>{},
      matchingRecords: matches,
      reviewNotes: SmartJson.optionalString(json, 'review_notes'),
      createdAt:
          SmartJson.optionalDateTime(json, 'created_at') ?? now,
      updatedAt:
          SmartJson.optionalDateTime(json, 'updated_at') ?? now,
    );
  }
}
