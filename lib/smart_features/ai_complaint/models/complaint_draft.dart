import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/json_parsing.dart';

/// Urgency level suggested by the backend AI formatter (advisory only).
enum ComplaintUrgency {
  low('low'),
  medium('medium'),
  high('high'),
  critical('critical');

  const ComplaintUrgency(this.wireValue);
  final String wireValue;

  String get displayLabel => switch (this) {
    ComplaintUrgency.low => 'Low',
    ComplaintUrgency.medium => 'Medium',
    ComplaintUrgency.high => 'High',
    ComplaintUrgency.critical => 'Critical',
  };

  static ComplaintUrgency fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'low' || 'منخفضة' => ComplaintUrgency.low,
      'high' || 'عالية' => ComplaintUrgency.high,
      'critical' || 'urgent' || 'طارئة' || 'حرجة' => ComplaintUrgency.critical,
      _ => ComplaintUrgency.medium,
    };
  }
}

/// Structured complaint draft returned by the backend AI formatting endpoint.
///
/// POLICY GUARDRAILS:
/// - Generated strictly by the backend; Flutter never contains AI API keys.
/// - Advisory draft only: never invents facts and never determines humanitarian
///   eligibility.
/// - Must be reviewed, optionally edited, and explicitly approved by the user
///   before final submission.
class ComplaintDraft {
  const ComplaintDraft({
    required this.title,
    required this.category,
    required this.description,
    required this.suggestedUrgency,
    required this.suggestedResponsibleOrganization,
    required this.requestedAction,
    required this.sourceText,
    required this.languageCode,
    this.isUserApproved = false,
    this.advisoryNotice = defaultAdvisoryNotice,
  });

  static const String defaultAdvisoryNotice =
      'AI formatting organizes your statement only. It does not invent facts or decide humanitarian eligibility. Please review and edit before approving.';

  final String title;
  final String category;
  final String description;
  final ComplaintUrgency suggestedUrgency;
  final String suggestedResponsibleOrganization;
  final String requestedAction;
  final String sourceText;
  final String languageCode;
  final bool isUserApproved;
  final String advisoryNotice;

  /// Explicitly documents that client/AI drafts never determine eligibility.
  bool get determinesHumanitarianEligibility => false;

  bool get isReadyForSubmission =>
      isUserApproved &&
      title.trim().isNotEmpty &&
      category.trim().isNotEmpty &&
      description.trim().isNotEmpty &&
      suggestedResponsibleOrganization.trim().isNotEmpty &&
      requestedAction.trim().isNotEmpty;

  ComplaintDraft copyWith({
    String? title,
    String? category,
    String? description,
    ComplaintUrgency? suggestedUrgency,
    String? suggestedResponsibleOrganization,
    String? requestedAction,
    String? languageCode,
    bool? isUserApproved,
    String? advisoryNotice,
  }) {
    return ComplaintDraft(
      title: title ?? this.title,
      category: category ?? this.category,
      description: description ?? this.description,
      suggestedUrgency: suggestedUrgency ?? this.suggestedUrgency,
      suggestedResponsibleOrganization:
          suggestedResponsibleOrganization ??
          this.suggestedResponsibleOrganization,
      requestedAction: requestedAction ?? this.requestedAction,
      sourceText: sourceText,
      languageCode: languageCode ?? this.languageCode,
      isUserApproved: isUserApproved ?? this.isUserApproved,
      advisoryNotice: advisoryNotice ?? this.advisoryNotice,
    );
  }

  Map<String, dynamic> toSubmissionPayload() {
    return <String, dynamic>{
      'title': title.trim(),
      'category': category.trim(),
      'description': description.trim(),
      'urgency': suggestedUrgency.wireValue,
      'responsible_organization': suggestedResponsibleOrganization.trim(),
      'requested_action': requestedAction.trim(),
      'original_statement': sourceText.trim(),
      'language': languageCode,
      'user_approved': isUserApproved,
    };
  }

  factory ComplaintDraft.fromBackendJson(
    Map<String, dynamic> json, {
    required String sourceText,
  }) {
    final container = json['draft'] is Map
        ? SmartJson.asMap(json['draft'], context: 'complaint_draft')
        : (json['data'] is Map
              ? SmartJson.asMap(json['data'], context: 'complaint_draft')
              : json);

    final title = SmartJson.requireString(
      container,
      'title',
      aliases: const ['complaint_title'],
      context: 'complaint_draft',
    );
    final category = SmartJson.requireString(
      container,
      'category',
      aliases: const ['complaint_category'],
      context: 'complaint_draft',
    );
    final description = SmartJson.requireString(
      container,
      'description',
      aliases: const ['formatted_description', 'summary'],
      context: 'complaint_draft',
    );
    final suggestedOrg = SmartJson.requireString(
      container,
      'suggested_responsible_organization',
      aliases: const ['responsible_organization', 'suggested_organization'],
      context: 'complaint_draft',
    );
    final requestedAction = SmartJson.requireString(
      container,
      'requested_action',
      aliases: const ['action_requested'],
      context: 'complaint_draft',
    );
    final urgencyRaw = SmartJson.optionalString(
      container,
      'suggested_urgency',
      aliases: const ['urgency', 'priority'],
    );
    final languageCode =
        SmartJson.optionalString(
          container,
          'language',
          aliases: const ['detected_language'],
        ) ??
        ArabicTextUtils.detectLanguageCode(sourceText);

    return ComplaintDraft(
      title: title,
      category: category,
      description: description,
      suggestedUrgency: ComplaintUrgency.fromWireValue(urgencyRaw),
      suggestedResponsibleOrganization: suggestedOrg,
      requestedAction: requestedAction,
      sourceText: sourceText,
      languageCode: languageCode,
      isUserApproved: false,
      advisoryNotice:
          SmartJson.optionalString(
            container,
            'advisory_notice',
            aliases: const ['disclaimer'],
          ) ??
          defaultAdvisoryNotice,
    );
  }
}

/// Result returned when submitting a user-approved complaint draft.
class ComplaintSubmissionResult {
  const ComplaintSubmissionResult({
    required this.submittedOnline,
    required this.referenceId,
    required this.idempotencyKey,
    this.message,
  });

  final bool submittedOnline;
  final String referenceId;
  final String idempotencyKey;
  final String? message;
}
