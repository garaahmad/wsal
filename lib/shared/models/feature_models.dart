/// Generic API result wrapper that transparently flags when fallback demo data
/// is returned because backend endpoints are unavailable.
class ApiResult<T> {
  const ApiResult({
    required this.data,
    this.isDemoFallback = false,
    this.notice,
  });

  final T data;
  final bool isDemoFallback;
  final String? notice;

  ApiResult<R> map<R>(R Function(T data) transform) {
    return ApiResult<R>(
      data: transform(data),
      isDemoFallback: isDemoFallback,
      notice: notice,
    );
  }
}

enum NeedCategory {
  food('food', 'Food & Nutrition', 'غذاء وتغذية'),
  water('water', 'Clean Water & WASH', 'مياه نظيفة وصرف صحي'),
  shelter('shelter', 'Shelter & Bedding', 'إيواء ومستلزمات مبيت'),
  medical('medical', 'Medical & Medication', 'رعاية طبية وأدوية'),
  clothing('clothing', 'Clothing & Hygiene', 'ملابس ومستلزمات نظافة'),
  accessibility('accessibility', 'Assistive Devices', 'أجهزة مساعدة وإتاحة'),
  education('education', 'Education Supplies', 'مستلزمات تعليمية'),
  other('other', 'Other Essential Need', 'احتياج أساسي آخر');

  const NeedCategory(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static NeedCategory fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => NeedCategory.other,
    );
  }
}

enum UrgencyLevel {
  low('low', 'Low', 'منخفضة'),
  medium('medium', 'Medium', 'متوسطة'),
  high('high', 'High', 'عالية'),
  critical('critical', 'Critical', 'حرجة');

  const UrgencyLevel(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static UrgencyLevel fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => UrgencyLevel.medium,
    );
  }
}

enum RequestStatus {
  submitted('submitted', 'Submitted', 'تم الإرسال'),
  underReview('under_review', 'Under Review', 'قيد المراجعة'),
  referred('referred', 'Referred', 'تمت الإحالة'),
  inProgress('in_progress', 'In Progress', 'قيد التنفيذ'),
  fulfilled('fulfilled', 'Fulfilled', 'مكتمل'),
  closed('closed', 'Closed', 'مغلق'),
  declined('declined', 'Declined', 'مرفوض');

  const RequestStatus(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  bool get isOpen =>
      this == submitted ||
      this == underReview ||
      this == referred ||
      this == inProgress;

  static RequestStatus fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => RequestStatus.submitted,
    );
  }
}

enum ServiceRequestCategory {
  healthcare('healthcare', 'Healthcare', 'الرعاية الصحية'),
  education('education', 'Education', 'التعليم'),
  legalAssistance('legal_assistance', 'Legal Assistance', 'المساعدة القانونية'),
  psychologicalSupport(
    'psychological_support',
    'Psychological Support',
    'الدعم النفسي',
  ),
  accessibilityServices(
    'accessibility_services',
    'Accessibility Services',
    'خدمات الإتاحة وذوي الإعاقة',
  ),
  otherHumanitarian(
    'other_humanitarian',
    'Other Humanitarian Services',
    'خدمات إنسانية أخرى',
  );

  const ServiceRequestCategory(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static ServiceRequestCategory fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => ServiceRequestCategory.otherHumanitarian,
    );
  }
}

enum ComplaintStatus {
  received('received', 'Received', 'تم الاستلام'),
  underConfidentialReview(
    'under_review',
    'Under Confidential Review',
    'قيد المراجعة السرية',
  ),
  actionTaken('action_taken', 'Action Taken', 'تم اتخاذ إجراء'),
  resolved('resolved', 'Resolved', 'تم الحل');

  const ComplaintStatus(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static ComplaintStatus fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => ComplaintStatus.received,
    );
  }
}

enum OpportunityApplicationStatus {
  notStarted('not_started', 'Not Applied', 'لم يتم التقديم'),
  externalLinkOpened(
    'external_link_opened',
    'External Link Opened (Unconfirmed)',
    'تم فتح الرابط الخارجي (غير مؤكد)',
  ),
  confirmedSubmitted(
    'confirmed_submitted',
    'Submission Confirmed',
    'تم تأكيد التقديم',
  ),
  underReview('under_review', 'Under Review', 'قيد المراجعة'),
  accepted('accepted', 'Accepted', 'مقبول'),
  rejected('rejected', 'Not Selected', 'غير مقبول');

  const OpportunityApplicationStatus(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static OpportunityApplicationStatus fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => OpportunityApplicationStatus.notStarted,
    );
  }
}

enum FieldVisitStatus {
  pending('pending', 'Pending Approval', 'بانتظار الموافقة'),
  approved('approved', 'Approved', 'معتمد'),
  rejected('rejected', 'Rejected', 'مرفوض'),
  completed('completed', 'Completed', 'مكتمل');

  const FieldVisitStatus(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static FieldVisitStatus fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => FieldVisitStatus.pending,
    );
  }
}

enum QrVerificationStatus {
  valid('valid', 'Verified', 'موثق وصالح'),
  expired('expired', 'Expired Token', 'رمز منتهي الصلاحية'),
  invalid('invalid', 'Invalid Token', 'رمز غير صالح'),
  revoked('revoked', 'Revoked Token', 'رمز ملغى');

  const QrVerificationStatus(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static QrVerificationStatus fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => QrVerificationStatus.invalid,
    );
  }
}

enum MapLocationType {
  shelter('shelter', 'Shelter', 'مركز إيواء'),
  healthcare('healthcare', 'Healthcare Center', 'مركز رعاية صحية'),
  education('education', 'Learning Center', 'مركز تعليمي'),
  legal('legal', 'Legal Aid Desk', 'مكتب مساعدة قانونية'),
  psychological('psychological', 'Psychosocial Support', 'مركز دعم نفسي'),
  accessibility('accessibility', 'Accessibility Hub', 'مركز خدمات الإتاحة'),
  humanitarian('humanitarian', 'Humanitarian Distribution', 'مركز توزيع إنساني');

  const MapLocationType(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static MapLocationType fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => MapLocationType.humanitarian,
    );
  }
}

class HouseholdMember {
  const HouseholdMember({
    required this.id,
    required this.fullName,
    required this.relationship,
    required this.age,
    required this.gender,
    this.hasDisabilityOrAccessibilityNeed = false,
    this.notes,
  });

  final String id;
  final String fullName;
  final String relationship;
  final int age;
  final String gender;
  final bool hasDisabilityOrAccessibilityNeed;
  final String? notes;

  factory HouseholdMember.fromJson(Map<String, dynamic> json) {
    return HouseholdMember(
      id: (json['id'] ?? '').toString(),
      fullName: (json['full_name'] ?? json['fullName'] ?? '').toString(),
      relationship: (json['relationship'] ?? '').toString(),
      age: (json['age'] is num) ? (json['age'] as num).toInt() : 0,
      gender: (json['gender'] ?? 'unspecified').toString(),
      hasDisabilityOrAccessibilityNeed:
          (json['has_accessibility_need'] ?? false) == true,
      notes: json['notes'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'relationship': relationship,
    'age': age,
    'gender': gender,
    'has_accessibility_need': hasDisabilityOrAccessibilityNeed,
    if (notes != null && notes!.isNotEmpty) 'notes': notes,
  };
}

class ConsentPreferences {
  const ConsentPreferences({
    required this.dataStorageConsent,
    required this.partnerSharingConsent,
    required this.medicalReferralConsent,
    required this.contactPermission,
    this.consentedAt,
  });

  final bool dataStorageConsent;
  final bool partnerSharingConsent;
  final bool medicalReferralConsent;
  final bool contactPermission;
  final DateTime? consentedAt;

  factory ConsentPreferences.fromJson(Map<String, dynamic> json) {
    return ConsentPreferences(
      dataStorageConsent: (json['data_storage_consent'] ?? false) == true,
      partnerSharingConsent: (json['partner_sharing_consent'] ?? false) == true,
      medicalReferralConsent:
          (json['medical_referral_consent'] ?? false) == true,
      contactPermission: (json['contact_permission'] ?? false) == true,
      consentedAt: json['consented_at'] is String
          ? DateTime.tryParse(json['consented_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'data_storage_consent': dataStorageConsent,
    'partner_sharing_consent': partnerSharingConsent,
    'medical_referral_consent': medicalReferralConsent,
    'contact_permission': contactPermission,
    if (consentedAt != null) 'consented_at': consentedAt!.toIso8601String(),
  };
}

class BeneficiaryProfile {
  const BeneficiaryProfile({
    required this.id,
    required this.referenceNumber,
    required this.fullName,
    required this.familyName,
    required this.householdSize,
    required this.shelterId,
    required this.shelterName,
    required this.householdMembers,
    required this.consent,
    this.phone,
    this.alternativeContact,
    this.preferredLanguage = 'ar',
    this.verifiedAt,
  });

  final String id;
  final String referenceNumber;
  final String fullName;
  final String familyName;
  final int householdSize;
  final String shelterId;
  final String shelterName;
  final String? phone;
  final String? alternativeContact;
  final String preferredLanguage;
  final DateTime? verifiedAt;
  final List<HouseholdMember> householdMembers;
  final ConsentPreferences consent;

  factory BeneficiaryProfile.fromJson(Map<String, dynamic> json) {
    final membersRaw = json['household_members'];
    final members = membersRaw is List
        ? membersRaw
              .whereType<Map<String, dynamic>>()
              .map(HouseholdMember.fromJson)
              .toList(growable: false)
        : const <HouseholdMember>[];

    return BeneficiaryProfile(
      id: (json['id'] ?? '').toString(),
      referenceNumber:
          (json['reference_number'] ?? json['referenceNumber'] ?? 'AB-PENDING')
              .toString(),
      fullName: (json['full_name'] ?? json['fullName'] ?? '').toString(),
      familyName: (json['family_name'] ?? json['familyName'] ?? '').toString(),
      householdSize: (json['household_size'] is num)
          ? (json['household_size'] as num).toInt()
          : (members.length + 1),
      shelterId: (json['shelter_id'] ?? '').toString(),
      shelterName: (json['shelter_name'] ?? '').toString(),
      phone: json['phone'] as String?,
      alternativeContact: json['alternative_contact'] as String?,
      preferredLanguage: (json['preferred_language'] ?? 'ar').toString(),
      verifiedAt: json['verified_at'] is String
          ? DateTime.tryParse(json['verified_at'] as String)
          : null,
      householdMembers: members,
      consent: json['consent'] is Map<String, dynamic>
          ? ConsentPreferences.fromJson(json['consent'] as Map<String, dynamic>)
          : const ConsentPreferences(
              dataStorageConsent: true,
              partnerSharingConsent: true,
              medicalReferralConsent: false,
              contactPermission: true,
            ),
    );
  }
}

class BeneficiaryRegistrationPayload {
  const BeneficiaryRegistrationPayload({
    required this.headOfHouseholdName,
    required this.familyName,
    required this.nationalOrTempId,
    required this.shelterId,
    required this.shelterName,
    required this.hasContactInfo,
    this.phone,
    this.alternativeContact,
    required this.householdMembers,
    required this.selectedNeeds,
    required this.consent,
    this.specialNotes,
  });

  final String headOfHouseholdName;
  final String familyName;
  final String nationalOrTempId;
  final String shelterId;
  final String shelterName;
  final bool hasContactInfo;
  final String? phone;
  final String? alternativeContact;
  final List<HouseholdMember> householdMembers;
  final List<NeedCategory> selectedNeeds;
  final ConsentPreferences consent;
  final String? specialNotes;

  Map<String, dynamic> toJson() => {
    'head_of_household_name': headOfHouseholdName,
    'family_name': familyName,
    'document_identifier': nationalOrTempId,
    'shelter_id': shelterId,
    'has_contact_info': hasContactInfo,
    if (hasContactInfo && phone != null && phone!.isNotEmpty) 'phone': phone,
    if (hasContactInfo &&
        alternativeContact != null &&
        alternativeContact!.isNotEmpty)
      'alternative_contact': alternativeContact,
    'household_members': householdMembers.map((m) => m.toJson()).toList(),
    'initial_needs': selectedNeeds.map((n) => n.wireValue).toList(),
    'consent': consent.toJson(),
    if (specialNotes != null && specialNotes!.isNotEmpty)
      'special_notes': specialNotes,
  };
}

class DocumentAttachment {
  const DocumentAttachment({
    required this.name,
    this.path,
    this.sizeBytes = 0,
    this.mimeType,
  });

  final String name;
  final String? path;
  final int sizeBytes;
  final String? mimeType;

  String get formattedSize {
    if (sizeBytes <= 0) return 'Attached';
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory DocumentAttachment.fromJson(Map<String, dynamic> json) {
    return DocumentAttachment(
      name: (json['name'] ?? json['filename'] ?? 'document').toString(),
      path: json['url'] as String? ?? json['path'] as String?,
      sizeBytes: (json['size_bytes'] is num)
          ? (json['size_bytes'] as num).toInt()
          : 0,
      mimeType: json['mime_type'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (path != null) 'path': path,
    'size_bytes': sizeBytes,
    if (mimeType != null) 'mime_type': mimeType,
  };
}

class NeedItem {
  const NeedItem({
    required this.id,
    required this.referenceCode,
    required this.category,
    required this.urgency,
    required this.description,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.beneficiaryRef,
    this.shelterName,
    this.assignedOrganization,
    this.attachments = const [],
  });

  final String id;
  final String referenceCode;
  final NeedCategory category;
  final UrgencyLevel urgency;
  final String description;
  final RequestStatus status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? beneficiaryRef;
  final String? shelterName;
  final String? assignedOrganization;
  final List<DocumentAttachment> attachments;

  factory NeedItem.fromJson(Map<String, dynamic> json) {
    final attRaw = json['attachments'];
    return NeedItem(
      id: (json['id'] ?? '').toString(),
      referenceCode: (json['reference_code'] ?? 'ND-${json['id']}').toString(),
      category: NeedCategory.fromWire(json['category'] as String?),
      urgency: UrgencyLevel.fromWire(json['urgency'] as String?),
      description: (json['description'] ?? '').toString(),
      status: RequestStatus.fromWire(json['status'] as String?),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt: json['updated_at'] is String
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      beneficiaryRef: json['beneficiary_ref'] as String?,
      shelterName: json['shelter_name'] as String?,
      assignedOrganization: json['assigned_organization'] as String?,
      attachments: attRaw is List
          ? attRaw
                .whereType<Map<String, dynamic>>()
                .map(DocumentAttachment.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  NeedItem copyWith({
    RequestStatus? status,
    String? assignedOrganization,
    DateTime? updatedAt,
  }) {
    return NeedItem(
      id: id,
      referenceCode: referenceCode,
      category: category,
      urgency: urgency,
      description: description,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      beneficiaryRef: beneficiaryRef,
      shelterName: shelterName,
      assignedOrganization: assignedOrganization ?? this.assignedOrganization,
      attachments: attachments,
    );
  }
}

class ServiceRequestItem {
  const ServiceRequestItem({
    required this.id,
    required this.referenceCode,
    required this.category,
    required this.title,
    required this.description,
    required this.urgency,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.providerName,
    this.shelterName,
    this.appointmentInfo,
    this.attachments = const [],
  });

  final String id;
  final String referenceCode;
  final ServiceRequestCategory category;
  final String title;
  final String description;
  final UrgencyLevel urgency;
  final RequestStatus status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? providerName;
  final String? shelterName;
  final String? appointmentInfo;
  final List<DocumentAttachment> attachments;

  factory ServiceRequestItem.fromJson(Map<String, dynamic> json) {
    final attRaw = json['attachments'];
    return ServiceRequestItem(
      id: (json['id'] ?? '').toString(),
      referenceCode: (json['reference_code'] ?? 'SR-${json['id']}').toString(),
      category: ServiceRequestCategory.fromWire(json['category'] as String?),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      urgency: UrgencyLevel.fromWire(json['urgency'] as String?),
      status: RequestStatus.fromWire(json['status'] as String?),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt: json['updated_at'] is String
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      providerName: json['provider_name'] as String?,
      shelterName: json['shelter_name'] as String?,
      appointmentInfo: json['appointment_info'] as String?,
      attachments: attRaw is List
          ? attRaw
                .whereType<Map<String, dynamic>>()
                .map(DocumentAttachment.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class AidDistributionRecord {
  const AidDistributionRecord({
    required this.id,
    required this.beneficiaryRef,
    required this.beneficiaryLabel,
    required this.aidType,
    required this.quantitySummary,
    required this.organizationName,
    required this.shelterName,
    required this.distributedAt,
    required this.verifiedByQr,
    this.notes,
  });

  final String id;
  final String beneficiaryRef;
  final String beneficiaryLabel;
  final String aidType;
  final String quantitySummary;
  final String organizationName;
  final String shelterName;
  final DateTime distributedAt;
  final bool verifiedByQr;
  final String? notes;

  factory AidDistributionRecord.fromJson(Map<String, dynamic> json) {
    return AidDistributionRecord(
      id: (json['id'] ?? '').toString(),
      beneficiaryRef: (json['beneficiary_ref'] ?? '').toString(),
      beneficiaryLabel: (json['beneficiary_label'] ?? '').toString(),
      aidType: (json['aid_type'] ?? '').toString(),
      quantitySummary: (json['quantity_summary'] ?? '').toString(),
      organizationName: (json['organization_name'] ?? '').toString(),
      shelterName: (json['shelter_name'] ?? '').toString(),
      distributedAt:
          DateTime.tryParse((json['distributed_at'] ?? '').toString()) ??
          DateTime.now(),
      verifiedByQr: (json['verified_by_qr'] ?? false) == true,
      notes: json['notes'] as String?,
    );
  }
}

class BeneficiaryDashboardData {
  const BeneficiaryDashboardData({
    required this.profile,
    required this.needs,
    required this.serviceRequests,
    required this.aidHistory,
    required this.unreadNotifications,
  });

  final BeneficiaryProfile profile;
  final List<NeedItem> needs;
  final List<ServiceRequestItem> serviceRequests;
  final List<AidDistributionRecord> aidHistory;
  final int unreadNotifications;

  List<ServiceRequestItem> get openRequests =>
      serviceRequests.where((r) => r.status.isOpen).toList(growable: false);
}

class ComplaintReceipt {
  const ComplaintReceipt({
    required this.trackingReference,
    required this.status,
    required this.submittedAt,
    required this.category,
  });

  final String trackingReference;
  final ComplaintStatus status;
  final DateTime submittedAt;
  final String category;

  factory ComplaintReceipt.fromJson(Map<String, dynamic> json) {
    return ComplaintReceipt(
      trackingReference: (json['tracking_reference'] ?? '').toString(),
      status: ComplaintStatus.fromWire(json['status'] as String?),
      submittedAt:
          DateTime.tryParse((json['submitted_at'] ?? '').toString()) ??
          DateTime.now(),
      category: (json['category'] ?? 'general').toString(),
    );
  }
}

class ComplaintTrackingInfo {
  const ComplaintTrackingInfo({
    required this.trackingReference,
    required this.category,
    required this.status,
    required this.submittedAt,
    required this.lastUpdatedAt,
    required this.publicStatusNote,
  });

  final String trackingReference;
  final String category;
  final ComplaintStatus status;
  final DateTime submittedAt;
  final DateTime lastUpdatedAt;

  /// Never includes any submitter identity or personal metadata.
  final String publicStatusNote;

  factory ComplaintTrackingInfo.fromJson(Map<String, dynamic> json) {
    return ComplaintTrackingInfo(
      trackingReference: (json['tracking_reference'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      status: ComplaintStatus.fromWire(json['status'] as String?),
      submittedAt:
          DateTime.tryParse((json['submitted_at'] ?? '').toString()) ??
          DateTime.now(),
      lastUpdatedAt:
          DateTime.tryParse((json['last_updated_at'] ?? '').toString()) ??
          DateTime.now(),
      publicStatusNote: (json['status_note'] ?? '').toString(),
    );
  }
}

/// Anonymized confidential complaint record visible ONLY to authorized oversight (`superAdmin`).
class ConfidentialComplaintCase {
  const ConfidentialComplaintCase({
    required this.trackingReference,
    required this.category,
    required this.description,
    required this.status,
    required this.submittedAt,
    required this.statusNote,
  });

  final String trackingReference;
  final String category;
  final String description;
  final ComplaintStatus status;
  final DateTime submittedAt;
  final String statusNote;
}

class IncomingReferral {
  const IncomingReferral({
    required this.id,
    required this.beneficiaryRef,
    required this.serviceCategory,
    required this.urgency,
    required this.shelterName,
    required this.summary,
    required this.status,
    required this.referredAt,
  });

  final String id;
  final String beneficiaryRef;
  final ServiceRequestCategory serviceCategory;
  final UrgencyLevel urgency;
  final String shelterName;
  final String summary;
  final RequestStatus status;
  final DateTime referredAt;

  IncomingReferral copyWith({RequestStatus? status}) => IncomingReferral(
    id: id,
    beneficiaryRef: beneficiaryRef,
    serviceCategory: serviceCategory,
    urgency: urgency,
    shelterName: shelterName,
    summary: summary,
    status: status ?? this.status,
    referredAt: referredAt,
  );
}

class OrganizationServiceItem {
  const OrganizationServiceItem({
    required this.id,
    required this.name,
    required this.category,
    required this.capacityPerWeek,
    required this.activeCases,
    required this.isAvailable,
    required this.operatingArea,
  });

  final String id;
  final String name;
  final ServiceRequestCategory category;
  final int capacityPerWeek;
  final int activeCases;
  final bool isAvailable;
  final String operatingArea;

  OrganizationServiceItem copyWith({bool? isAvailable}) =>
      OrganizationServiceItem(
        id: id,
        name: name,
        category: category,
        capacityPerWeek: capacityPerWeek,
        activeCases: activeCases,
        isAvailable: isAvailable ?? this.isAvailable,
        operatingArea: operatingArea,
      );
}

class CoverageStat {
  const CoverageStat({
    required this.categoryLabel,
    required this.coveredCount,
    required this.totalCount,
  });

  final String categoryLabel;
  final int coveredCount;
  final int totalCount;

  double get ratio => totalCount <= 0 ? 0 : (coveredCount / totalCount).clamp(0, 1);
}

class OrganizationProfile {
  const OrganizationProfile({
    required this.id,
    required this.name,
    required this.registrationCode,
    required this.focusAreas,
    required this.contactEmail,
    required this.contactPhone,
    required this.isVerified,
    required this.activeSheltersCount,
  });

  final String id;
  final String name;
  final String registrationCode;
  final List<String> focusAreas;
  final String contactEmail;
  final String contactPhone;
  final bool isVerified;
  final int activeSheltersCount;
}

class OrganizationDashboardData {
  const OrganizationDashboardData({
    required this.profile,
    required this.incomingReferrals,
    required this.uncoveredNeeds,
    required this.services,
    required this.aidDistributions,
    required this.coverageStats,
  });

  final OrganizationProfile profile;
  final List<IncomingReferral> incomingReferrals;
  final List<NeedItem> uncoveredNeeds;
  final List<OrganizationServiceItem> services;
  final List<AidDistributionRecord> aidDistributions;
  final List<CoverageStat> coverageStats;
}

class RegisteredFamilySummary {
  const RegisteredFamilySummary({
    required this.beneficiaryRef,
    required this.familyName,
    required this.headOfHousehold,
    required this.memberCount,
    required this.openNeedsCount,
    required this.hasUrgentCase,
    required this.registeredAt,
  });

  final String beneficiaryRef;
  final String familyName;
  final String headOfHousehold;
  final int memberCount;
  final int openNeedsCount;
  final bool hasUrgentCase;
  final DateTime registeredAt;
}

class DuplicateAlert {
  const DuplicateAlert({
    required this.id,
    required this.primaryRef,
    required this.candidateRef,
    required this.familyName,
    required this.similarityScore,
    required this.reason,
    this.resolvedAction,
  });

  final String id;
  final String primaryRef;
  final String candidateRef;
  final String familyName;
  final int similarityScore;
  final String reason;
  final String? resolvedAction;

  bool get isResolved => resolvedAction != null;

  DuplicateAlert copyWith({String? resolvedAction}) => DuplicateAlert(
    id: id,
    primaryRef: primaryRef,
    candidateRef: candidateRef,
    familyName: familyName,
    similarityScore: similarityScore,
    reason: reason,
    resolvedAction: resolvedAction ?? this.resolvedAction,
  );
}

class FieldVisitRequest {
  const FieldVisitRequest({
    required this.id,
    required this.shelterName,
    required this.organizationName,
    required this.purpose,
    required this.requestedDate,
    required this.status,
    this.teamSize = 3,
    this.reviewNote,
  });

  final String id;
  final String shelterName;
  final String organizationName;
  final String purpose;
  final DateTime requestedDate;
  final FieldVisitStatus status;
  final int teamSize;
  final String? reviewNote;

  FieldVisitRequest copyWith({FieldVisitStatus? status, String? reviewNote}) =>
      FieldVisitRequest(
        id: id,
        shelterName: shelterName,
        organizationName: organizationName,
        purpose: purpose,
        requestedDate: requestedDate,
        status: status ?? this.status,
        teamSize: teamSize,
        reviewNote: reviewNote ?? this.reviewNote,
      );
}

class ShelterInfo {
  const ShelterInfo({
    required this.id,
    required this.name,
    required this.region,
    required this.capacityFamilies,
    required this.registeredFamiliesCount,
    required this.managerName,
    required this.contactPhone,
    required this.availableUtilities,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String region;
  final int capacityFamilies;
  final int registeredFamiliesCount;
  final String managerName;
  final String contactPhone;
  final List<String> availableUtilities;
  final bool isActive;

  double get occupancyRatio => capacityFamilies <= 0
      ? 0
      : (registeredFamiliesCount / capacityFamilies).clamp(0, 1);
}

class ShelterManagerDashboardData {
  const ShelterManagerDashboardData({
    required this.shelter,
    required this.families,
    required this.totalNeedsCount,
    required this.urgentCases,
    required this.potentialDuplicates,
    required this.aidDistributions,
    required this.fieldVisits,
  });

  final ShelterInfo shelter;
  final List<RegisteredFamilySummary> families;
  final int totalNeedsCount;
  final List<NeedItem> urgentCases;
  final List<DuplicateAlert> potentialDuplicates;
  final List<AidDistributionRecord> aidDistributions;
  final List<FieldVisitRequest> fieldVisits;
}

class OrganizationSummary {
  const OrganizationSummary({
    required this.id,
    required this.name,
    required this.sector,
    required this.status,
    required this.activeCases,
  });

  final String id;
  final String name;
  final String sector;
  final String status;
  final int activeCases;

  OrganizationSummary copyWith({String? status}) => OrganizationSummary(
    id: id,
    name: name,
    sector: sector,
    status: status ?? this.status,
    activeCases: activeCases,
  );
}

class SystemUserSummary {
  const SystemUserSummary({
    required this.id,
    required this.fullName,
    required this.email,
    required this.roleWire,
    required this.isVerified,
    required this.affiliation,
  });

  final String id;
  final String fullName;
  final String email;
  final String roleWire;
  final bool isVerified;
  final String affiliation;

  SystemUserSummary copyWith({bool? isVerified}) => SystemUserSummary(
    id: id,
    fullName: fullName,
    email: email,
    roleWire: roleWire,
    isVerified: isVerified ?? this.isVerified,
    affiliation: affiliation,
  );
}

class CoverageGapItem {
  const CoverageGapItem({
    required this.shelterName,
    required this.category,
    required this.unmetCount,
    required this.totalDemand,
  });

  final String shelterName;
  final String category;
  final int unmetCount;
  final int totalDemand;

  double get gapPercent =>
      totalDemand <= 0 ? 0 : (unmetCount / totalDemand).clamp(0, 1);
}

class SystemActivityLog {
  const SystemActivityLog({
    required this.id,
    required this.actor,
    required this.action,
    required this.target,
    required this.timestamp,
  });

  final String id;
  final String actor;
  final String action;
  final String target;
  final DateTime timestamp;
}

class SuperAdminDashboardData {
  const SuperAdminDashboardData({
    required this.totalBeneficiaries,
    required this.totalOrganizations,
    required this.totalShelters,
    required this.openUrgentNeeds,
    required this.coverageRatePercent,
    required this.organizations,
    required this.shelters,
    required this.users,
    required this.pendingFieldVisits,
    required this.coverageGaps,
    required this.recentActivity,
  });

  final int totalBeneficiaries;
  final int totalOrganizations;
  final int totalShelters;
  final int openUrgentNeeds;
  final int coverageRatePercent;
  final List<OrganizationSummary> organizations;
  final List<ShelterInfo> shelters;
  final List<SystemUserSummary> users;
  final List<FieldVisitRequest> pendingFieldVisits;
  final List<CoverageGapItem> coverageGaps;
  final List<SystemActivityLog> recentActivity;
}

class OpportunityItem {
  const OpportunityItem({
    required this.id,
    required this.title,
    required this.organizationName,
    required this.category,
    required this.description,
    required this.applicationUrl,
    required this.deadline,
    required this.supportsStatusTracking,
    required this.applicationStatus,
    this.eligibilitySummary,
    this.lastStatusSyncedAt,
  });

  final String id;
  final String title;
  final String organizationName;
  final String category;
  final String description;
  final String applicationUrl;
  final DateTime deadline;
  final bool supportsStatusTracking;
  final OpportunityApplicationStatus applicationStatus;
  final String? eligibilitySummary;
  final DateTime? lastStatusSyncedAt;

  OpportunityItem copyWith({
    OpportunityApplicationStatus? applicationStatus,
    DateTime? lastStatusSyncedAt,
  }) => OpportunityItem(
    id: id,
    title: title,
    organizationName: organizationName,
    category: category,
    description: description,
    applicationUrl: applicationUrl,
    deadline: deadline,
    supportsStatusTracking: supportsStatusTracking,
    applicationStatus: applicationStatus ?? this.applicationStatus,
    eligibilitySummary: eligibilitySummary,
    lastStatusSyncedAt: lastStatusSyncedAt ?? this.lastStatusSyncedAt,
  );
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.createdAt,
    required this.isRead,
    required this.deepLinkRoute,
  });

  final String id;
  final String title;
  final String body;
  final String category;
  final DateTime createdAt;
  final bool isRead;
  final String deepLinkRoute;

  AppNotificationItem copyWith({bool? isRead}) => AppNotificationItem(
    id: id,
    title: title,
    body: body,
    category: category,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
    deepLinkRoute: deepLinkRoute,
  );
}

class BeneficiaryQrToken {
  const BeneficiaryQrToken({
    required this.beneficiaryRef,
    required this.beneficiaryName,
    required this.shelterName,
    required this.token,
    required this.issuedAt,
    required this.expiresAt,
  });

  final String beneficiaryRef;
  final String beneficiaryName;
  final String shelterName;
  final String token;
  final DateTime issuedAt;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class QrVerificationResult {
  const QrVerificationResult({
    required this.status,
    required this.message,
    this.beneficiaryRef,
    this.beneficiaryName,
    this.shelterName,
    this.householdSize,
    this.verifiedAt,
    this.expiredAt,
  });

  final QrVerificationStatus status;
  final String message;
  final String? beneficiaryRef;
  final String? beneficiaryName;
  final String? shelterName;
  final int? householdSize;
  final DateTime? verifiedAt;
  final DateTime? expiredAt;
}

/// Shelter or authorized service center ONLY.
///
/// PRIVACY INVARIANT: Precise beneficiary home/tent coordinates are NEVER
/// represented in this model or rendered on the map.
class AuthorizedMapLocation {
  const AuthorizedMapLocation({
    required this.id,
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
    required this.districtLabel,
    required this.operatingHours,
    required this.servicesOffered,
    required this.isAuthorizedFacility,
    this.contactPhone,
    this.capacityNote,
    this.accessibilityNote,
  });

  final String id;
  final String name;
  final MapLocationType type;
  final double latitude;
  final double longitude;
  final String districtLabel;
  final String operatingHours;
  final List<String> servicesOffered;
  final bool isAuthorizedFacility;
  final String? contactPhone;
  final String? capacityNote;
  final String? accessibilityNote;
}
