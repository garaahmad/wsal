import 'dart:math';

import '../models/feature_models.dart';

/// Clearly labeled DEMO fallback store used ONLY when live backend API
/// endpoints are unreachable in non-production builds.
///
/// Every repository response sourced from here sets `ApiResult.isDemoFallback = true`
/// so the UI displays an unmistakable Demo Mode notice.
class DemoFallbackStore {
  DemoFallbackStore() {
    _seed();
  }

  late BeneficiaryProfile beneficiaryProfile;
  late List<ShelterInfo> shelters;
  late List<NeedItem> needs;
  late List<ServiceRequestItem> serviceRequests;
  late List<AidDistributionRecord> aidHistory;
  late List<ConfidentialComplaintCase> complaints;
  late List<IncomingReferral> incomingReferrals;
  late List<OrganizationServiceItem> orgServices;
  late OrganizationProfile orgProfile;
  late List<CoverageStat> coverageStats;
  late List<RegisteredFamilySummary> registeredFamilies;
  late List<DuplicateAlert> duplicateAlerts;
  late List<FieldVisitRequest> fieldVisits;
  late List<OrganizationSummary> adminOrganizations;
  late List<SystemUserSummary> adminUsers;
  late List<CoverageGapItem> coverageGaps;
  late List<SystemActivityLog> systemActivity;
  late List<OpportunityItem> opportunities;
  late List<AppNotificationItem> notifications;
  late List<AuthorizedMapLocation> mapLocations;
  late BeneficiaryQrToken activeQrToken;

  void _seed() {
    final now = DateTime.now();

    shelters = [
      const ShelterInfo(
        id: 'shl-01',
        name: 'Al-Amal Community Shelter (North)',
        region: 'North District — Zone B',
        capacityFamilies: 180,
        registeredFamiliesCount: 156,
        managerName: 'Samira Khalil',
        contactPhone: '+970 59 730 1122',
        availableUtilities: [
          'Clean Water Tank',
          'Solar Power',
          'First Aid Room',
          'Accessible Ramp',
        ],
      ),
      const ShelterInfo(
        id: 'shl-02',
        name: 'Al-Salam School Shelter (Central)',
        region: 'Central District — Zone A',
        capacityFamilies: 140,
        registeredFamiliesCount: 132,
        managerName: 'Mahmoud Odeh',
        contactPhone: '+970 59 742 3300',
        availableUtilities: [
          'Water Station',
          'Child Friendly Space',
          'Clinic Visit Point',
        ],
      ),
      const ShelterInfo(
        id: 'shl-03',
        name: 'Al-Noor Family Center (South)',
        region: 'South District — Zone C',
        capacityFamilies: 210,
        registeredFamiliesCount: 164,
        managerName: 'Heba Darwish',
        contactPhone: '+970 59 755 8890',
        availableUtilities: [
          'Wheelchair Accessible Washrooms',
          'Water Point',
          'Nutrition Desk',
        ],
      ),
    ];

    beneficiaryProfile = BeneficiaryProfile(
      id: 'ben-001',
      referenceNumber: 'AB-2026-04829',
      fullName: 'Layla Al-Mansour',
      familyName: 'Al-Mansour',
      householdSize: 5,
      shelterId: 'shl-01',
      shelterName: 'Al-Amal Community Shelter (North)',
      phone: '+970 59 201 4410',
      alternativeContact: 'Shelter Desk Ext. 14',
      preferredLanguage: 'ar',
      verifiedAt: now.subtract(const Duration(days: 12)),
      householdMembers: const [
        HouseholdMember(
          id: 'hm-1',
          fullName: 'Omar Al-Mansour',
          relationship: 'Spouse',
          age: 41,
          gender: 'Male',
          hasDisabilityOrAccessibilityNeed: true,
          notes: 'Mobility aid required',
        ),
        HouseholdMember(
          id: 'hm-2',
          fullName: 'Sara Al-Mansour',
          relationship: 'Daughter',
          age: 11,
          gender: 'Female',
        ),
        HouseholdMember(
          id: 'hm-3',
          fullName: 'Youssef Al-Mansour',
          relationship: 'Son',
          age: 7,
          gender: 'Male',
        ),
        HouseholdMember(
          id: 'hm-4',
          fullName: 'Fatima Al-Mansour',
          relationship: 'Mother',
          age: 68,
          gender: 'Female',
          hasDisabilityOrAccessibilityNeed: true,
          notes: 'Blood pressure medication',
        ),
      ],
      consent: ConsentPreferences(
        dataStorageConsent: true,
        partnerSharingConsent: true,
        medicalReferralConsent: true,
        contactPermission: true,
        consentedAt: now.subtract(const Duration(days: 12)),
      ),
    );

    needs = [
      NeedItem(
        id: 'nd-101',
        referenceCode: 'ND-2026-101',
        category: NeedCategory.medical,
        urgency: UrgencyLevel.critical,
        description:
            'Monthly hypertension medication refill for elderly household member (68y) and blood pressure check.',
        status: RequestStatus.inProgress,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 6)),
        beneficiaryRef: 'AB-2026-04829',
        shelterName: 'Al-Amal Community Shelter (North)',
        assignedOrganization: 'ReliefCare Medical & Aid',
        attachments: const [
          DocumentAttachment(
            name: 'prescription_summary.pdf',
            sizeBytes: 184320,
            mimeType: 'application/pdf',
          ),
        ],
      ),
      NeedItem(
        id: 'nd-102',
        referenceCode: 'ND-2026-102',
        category: NeedCategory.accessibility,
        urgency: UrgencyLevel.high,
        description:
            'Foldable walking cane and orthopedic support brace for household member with mobility impairment.',
        status: RequestStatus.underReview,
        createdAt: now.subtract(const Duration(days: 4)),
        beneficiaryRef: 'AB-2026-04829',
        shelterName: 'Al-Amal Community Shelter (North)',
      ),
      NeedItem(
        id: 'nd-103',
        referenceCode: 'ND-2026-103',
        category: NeedCategory.food,
        urgency: UrgencyLevel.medium,
        description:
            'Monthly family food parcel and infant/child nutrition pack for household of 5.',
        status: RequestStatus.fulfilled,
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 3)),
        beneficiaryRef: 'AB-2026-04829',
        shelterName: 'Al-Amal Community Shelter (North)',
        assignedOrganization: 'Hope Kitchen Network',
      ),
      NeedItem(
        id: 'nd-104',
        referenceCode: 'ND-2026-104',
        category: NeedCategory.water,
        urgency: UrgencyLevel.critical,
        description:
            'Emergency potable water jerrycans and hygiene kit for 6-person family in Block C.',
        status: RequestStatus.submitted,
        createdAt: now.subtract(const Duration(hours: 9)),
        beneficiaryRef: 'AB-2026-04910',
        shelterName: 'Al-Salam School Shelter (Central)',
      ),
      NeedItem(
        id: 'nd-105',
        referenceCode: 'ND-2026-105',
        category: NeedCategory.shelter,
        urgency: UrgencyLevel.high,
        description:
            'Thermal blankets and waterproof tarpaulin sheet before winter rain.',
        status: RequestStatus.submitted,
        createdAt: now.subtract(const Duration(days: 1)),
        beneficiaryRef: 'AB-2026-04955',
        shelterName: 'Al-Noor Family Center (South)',
      ),
    ];

    serviceRequests = [
      ServiceRequestItem(
        id: 'sr-201',
        referenceCode: 'SR-2026-201',
        category: ServiceRequestCategory.healthcare,
        title: 'Chronic Care & Prescription Consultation',
        description:
            'Requesting follow-up clinic appointment for hypertension monitoring and prescription renewal.',
        urgency: UrgencyLevel.high,
        status: RequestStatus.referred,
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(hours: 8)),
        providerName: 'ReliefCare Medical & Aid',
        shelterName: 'Al-Amal Community Shelter (North)',
        appointmentInfo: 'Tomorrow 10:30 AM — Clinic Room 2',
      ),
      ServiceRequestItem(
        id: 'sr-202',
        referenceCode: 'SR-2026-202',
        category: ServiceRequestCategory.education,
        title: 'Catch-up Learning Kit & Classes (Grades 2 & 6)',
        description:
            'Enrolling two children in accredited catch-up math and reading circles with notebooks.',
        urgency: UrgencyLevel.medium,
        status: RequestStatus.inProgress,
        createdAt: now.subtract(const Duration(days: 6)),
        providerName: 'BrightFuture Learning Hub',
        shelterName: 'Al-Amal Community Shelter (North)',
      ),
      ServiceRequestItem(
        id: 'sr-203',
        referenceCode: 'SR-2026-203',
        category: ServiceRequestCategory.legalAssistance,
        title: 'Civil ID & Birth Certificate Replacement Guidance',
        description:
            'Assistance replacing lost family civil registry documents during displacement.',
        urgency: UrgencyLevel.medium,
        status: RequestStatus.underReview,
        createdAt: now.subtract(const Duration(days: 5)),
        providerName: 'Civic Legal Aid Center',
        shelterName: 'Al-Amal Community Shelter (North)',
      ),
      ServiceRequestItem(
        id: 'sr-204',
        referenceCode: 'SR-2026-204',
        category: ServiceRequestCategory.psychologicalSupport,
        title: 'Child & Caregiver Psychosocial Support Session',
        description:
            'Confidential counseling and stress-relief group sessions for children experiencing sleep anxiety.',
        urgency: UrgencyLevel.high,
        status: RequestStatus.submitted,
        createdAt: now.subtract(const Duration(days: 1)),
        shelterName: 'Al-Amal Community Shelter (North)',
      ),
      ServiceRequestItem(
        id: 'sr-205',
        referenceCode: 'SR-2026-205',
        category: ServiceRequestCategory.accessibilityServices,
        title: 'Physiotherapy & Assistive Mobility Assessment',
        description:
            'Assessment for ergonomic walking aid and accessible shelter path accommodation.',
        urgency: UrgencyLevel.high,
        status: RequestStatus.fulfilled,
        createdAt: now.subtract(const Duration(days: 15)),
        updatedAt: now.subtract(const Duration(days: 7)),
        providerName: 'Mobility & Inclusion Partners',
        shelterName: 'Al-Amal Community Shelter (North)',
      ),
    ];

    aidHistory = [
      AidDistributionRecord(
        id: 'aid-301',
        beneficiaryRef: 'AB-2026-04829',
        beneficiaryLabel: 'Al-Mansour Family (5)',
        aidType: 'Family Food Parcel (Monthly)',
        quantitySummary: '1 Family Basket (22 kg) + Child Nutrition Pack',
        organizationName: 'Hope Kitchen Network',
        shelterName: 'Al-Amal Community Shelter (North)',
        distributedAt: now.subtract(const Duration(days: 3)),
        verifiedByQr: true,
        notes: 'Verified at Distribution Point A',
      ),
      AidDistributionRecord(
        id: 'aid-302',
        beneficiaryRef: 'AB-2026-04829',
        beneficiaryLabel: 'Al-Mansour Family (5)',
        aidType: 'Hygiene & Dignity Kit',
        quantitySummary: '2 Kits + Soap & Sanitizer Pack',
        organizationName: 'ReliefCare Medical & Aid',
        shelterName: 'Al-Amal Community Shelter (North)',
        distributedAt: now.subtract(const Duration(days: 9)),
        verifiedByQr: true,
      ),
      AidDistributionRecord(
        id: 'aid-303',
        beneficiaryRef: 'AB-2026-04829',
        beneficiaryLabel: 'Al-Mansour Family (5)',
        aidType: 'Winter Bedding Bundle',
        quantitySummary: '5 Thermal Blankets + 2 Sleeping Mats',
        organizationName: 'Shelter Support Alliance',
        shelterName: 'Al-Amal Community Shelter (North)',
        distributedAt: now.subtract(const Duration(days: 16)),
        verifiedByQr: true,
      ),
    ];

    complaints = [
      ConfidentialComplaintCase(
        trackingReference: 'CMP-7492-AX',
        category: 'Distribution Fairness',
        description:
            'Queue management during morning food parcel distribution lacked priority lane for elderly and persons with disabilities.',
        status: ComplaintStatus.underConfidentialReview,
        submittedAt: now.subtract(const Duration(days: 4)),
        statusNote:
            'Assigned to independent safeguarding officer. Shelter accessibility queue audit scheduled.',
      ),
      ConfidentialComplaintCase(
        trackingReference: 'CMP-5180-KM',
        category: 'Service Accessibility',
        description:
            'Requested sign-language or written materials at clinic intake desk so deaf visitors can communicate privately.',
        status: ComplaintStatus.actionTaken,
        submittedAt: now.subtract(const Duration(days: 9)),
        statusNote:
            'Visual Arabic/English intake boards delivered to clinic desk; staff orientation completed.',
      ),
    ];

    orgProfile = const OrganizationProfile(
      id: 'org-01',
      name: 'ReliefCare Medical & Aid',
      registrationCode: 'NGO-PS-2024-118',
      focusAreas: [
        'Primary Healthcare',
        'Chronic Medications',
        'WASH & Hygiene',
        'Assistive Devices',
      ],
      contactEmail: 'coordination@reliefcare-demo.org',
      contactPhone: '+970 59 811 2001',
      isVerified: true,
      activeSheltersCount: 3,
    );

    incomingReferrals = [
      IncomingReferral(
        id: 'ref-401',
        beneficiaryRef: 'AB-2026-04829',
        serviceCategory: ServiceRequestCategory.healthcare,
        urgency: UrgencyLevel.critical,
        shelterName: 'Al-Amal Community Shelter (North)',
        summary: 'Hypertension medication refill & clinician review for 68y adult.',
        status: RequestStatus.referred,
        referredAt: now.subtract(const Duration(hours: 5)),
      ),
      IncomingReferral(
        id: 'ref-402',
        beneficiaryRef: 'AB-2026-05104',
        serviceCategory: ServiceRequestCategory.accessibilityServices,
        urgency: UrgencyLevel.high,
        shelterName: 'Al-Noor Family Center (South)',
        summary: 'Pediatric wheelchair repair and cushioned seating replacement.',
        status: RequestStatus.underReview,
        referredAt: now.subtract(const Duration(days: 1)),
      ),
      IncomingReferral(
        id: 'ref-403',
        beneficiaryRef: 'AB-2026-04988',
        serviceCategory: ServiceRequestCategory.psychologicalSupport,
        urgency: UrgencyLevel.medium,
        shelterName: 'Al-Salam School Shelter (Central)',
        summary: 'Family counseling referral after displacement.',
        status: RequestStatus.inProgress,
        referredAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    orgServices = [
      const OrganizationServiceItem(
        id: 'os-1',
        name: 'Mobile Primary Health Clinic',
        category: ServiceRequestCategory.healthcare,
        capacityPerWeek: 120,
        activeCases: 94,
        isAvailable: true,
        operatingArea: 'North & Central Shelters',
      ),
      const OrganizationServiceItem(
        id: 'os-2',
        name: 'Chronic Medication Refill Desk',
        category: ServiceRequestCategory.healthcare,
        capacityPerWeek: 80,
        activeCases: 68,
        isAvailable: true,
        operatingArea: 'All 3 Shelters',
      ),
      const OrganizationServiceItem(
        id: 'os-3',
        name: 'Assistive Device Fitting & Repair',
        category: ServiceRequestCategory.accessibilityServices,
        capacityPerWeek: 35,
        activeCases: 29,
        isAvailable: true,
        operatingArea: 'North & South Shelters',
      ),
      const OrganizationServiceItem(
        id: 'os-4',
        name: 'Trauma-Informed Counseling Unit',
        category: ServiceRequestCategory.psychologicalSupport,
        capacityPerWeek: 45,
        activeCases: 45,
        isAvailable: false,
        operatingArea: 'Central Shelter',
      ),
    ];

    coverageStats = const [
      CoverageStat(
        categoryLabel: 'Healthcare',
        coveredCount: 142,
        totalCount: 165,
      ),
      CoverageStat(
        categoryLabel: 'Food & Nutrition',
        coveredCount: 210,
        totalCount: 240,
      ),
      CoverageStat(
        categoryLabel: 'Accessibility',
        coveredCount: 38,
        totalCount: 54,
      ),
      CoverageStat(
        categoryLabel: 'Psychosocial',
        coveredCount: 41,
        totalCount: 72,
      ),
    ];

    registeredFamilies = [
      RegisteredFamilySummary(
        beneficiaryRef: 'AB-2026-04829',
        familyName: 'Al-Mansour',
        headOfHousehold: 'Layla Al-Mansour',
        memberCount: 5,
        openNeedsCount: 2,
        hasUrgentCase: true,
        registeredAt: now.subtract(const Duration(days: 12)),
      ),
      RegisteredFamilySummary(
        beneficiaryRef: 'AB-2026-04910',
        familyName: 'Abu-Hamed',
        headOfHousehold: 'Khaled Abu-Hamed',
        memberCount: 6,
        openNeedsCount: 3,
        hasUrgentCase: true,
        registeredAt: now.subtract(const Duration(days: 8)),
      ),
      RegisteredFamilySummary(
        beneficiaryRef: 'AB-2026-04955',
        familyName: 'Al-Qasim',
        headOfHousehold: 'Mariam Al-Qasim',
        memberCount: 4,
        openNeedsCount: 1,
        hasUrgentCase: false,
        registeredAt: now.subtract(const Duration(days: 5)),
      ),
      RegisteredFamilySummary(
        beneficiaryRef: 'AB-2026-05012',
        familyName: 'Daraghmeh',
        headOfHousehold: 'Yasser Daraghmeh',
        memberCount: 7,
        openNeedsCount: 2,
        hasUrgentCase: false,
        registeredAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    duplicateAlerts = [
      const DuplicateAlert(
        id: 'dup-01',
        primaryRef: 'AB-2026-04910',
        candidateRef: 'AB-2026-05089',
        familyName: 'Abu-Hamed',
        similarityScore: 92,
        reason: 'Matching phone number + 5 identical household member names',
      ),
      const DuplicateAlert(
        id: 'dup-02',
        primaryRef: 'AB-2026-04771',
        candidateRef: 'AB-2026-05094',
        familyName: 'Nassar',
        similarityScore: 78,
        reason: 'Similar head-of-household name & same shelter block',
      ),
    ];

    fieldVisits = [
      FieldVisitRequest(
        id: 'fv-501',
        shelterName: 'Al-Amal Community Shelter (North)',
        organizationName: 'ReliefCare Medical & Aid',
        purpose: 'Mobile pediatric vaccination & chronic care clinic day',
        requestedDate: now.add(const Duration(days: 2)),
        status: FieldVisitStatus.pending,
        teamSize: 6,
      ),
      FieldVisitRequest(
        id: 'fv-502',
        shelterName: 'Al-Noor Family Center (South)',
        organizationName: 'Mobility & Inclusion Partners',
        purpose: 'Assistive device fitting and ramp safety inspection',
        requestedDate: now.add(const Duration(days: 4)),
        status: FieldVisitStatus.pending,
        teamSize: 4,
      ),
      FieldVisitRequest(
        id: 'fv-503',
        shelterName: 'Al-Salam School Shelter (Central)',
        organizationName: 'BrightFuture Learning Hub',
        purpose: 'Distribution of 90 school kits and teacher onboarding',
        requestedDate: now.subtract(const Duration(days: 1)),
        status: FieldVisitStatus.approved,
        teamSize: 5,
        reviewNote: 'Approved for 09:00–15:00 with shelter focal point.',
      ),
    ];

    adminOrganizations = [
      const OrganizationSummary(
        id: 'org-01',
        name: 'ReliefCare Medical & Aid',
        sector: 'Healthcare & WASH',
        status: 'approved',
        activeCases: 142,
      ),
      const OrganizationSummary(
        id: 'org-02',
        name: 'BrightFuture Learning Hub',
        sector: 'Education',
        status: 'approved',
        activeCases: 88,
      ),
      const OrganizationSummary(
        id: 'org-03',
        name: 'Civic Legal Aid Center',
        sector: 'Legal Assistance',
        status: 'pending',
        activeCases: 19,
      ),
      const OrganizationSummary(
        id: 'org-04',
        name: 'Mobility & Inclusion Partners',
        sector: 'Accessibility Services',
        status: 'approved',
        activeCases: 53,
      ),
    ];

    adminUsers = [
      const SystemUserSummary(
        id: 'u-1',
        fullName: 'Dr. Rami Haddad',
        email: 'rami@reliefcare-demo.org',
        roleWire: 'organization_manager',
        isVerified: true,
        affiliation: 'ReliefCare Medical & Aid',
      ),
      const SystemUserSummary(
        id: 'u-2',
        fullName: 'Samira Khalil',
        email: 'samira.shelter@demo.accessbridge.org',
        roleWire: 'shelter_manager',
        isVerified: true,
        affiliation: 'Al-Amal Community Shelter (North)',
      ),
      const SystemUserSummary(
        id: 'u-3',
        fullName: 'Karim Salameh',
        email: 'karim@civiclegal-demo.org',
        roleWire: 'organization_manager',
        isVerified: false,
        affiliation: 'Civic Legal Aid Center',
      ),
      const SystemUserSummary(
        id: 'u-4',
        fullName: 'Nadia Barakat',
        email: 'nadia.field@demo.accessbridge.org',
        roleWire: 'field_worker',
        isVerified: true,
        affiliation: 'AccessBridge Field Response Unit',
      ),
    ];

    coverageGaps = const [
      CoverageGapItem(
        shelterName: 'Al-Salam School Shelter (Central)',
        category: 'Psychological Support',
        unmetCount: 31,
        totalDemand: 48,
      ),
      CoverageGapItem(
        shelterName: 'Al-Noor Family Center (South)',
        category: 'Accessibility Services',
        unmetCount: 16,
        totalDemand: 28,
      ),
      CoverageGapItem(
        shelterName: 'Al-Amal Community Shelter (North)',
        category: 'Legal Assistance',
        unmetCount: 19,
        totalDemand: 35,
      ),
    ];

    systemActivity = [
      SystemActivityLog(
        id: 'act-1',
        actor: 'ReliefCare Medical & Aid',
        action: 'Accepted healthcare referral SR-2026-201',
        target: 'Al-Amal Community Shelter (North)',
        timestamp: now.subtract(const Duration(minutes: 28)),
      ),
      SystemActivityLog(
        id: 'act-2',
        actor: 'Samira Khalil',
        action: 'Flagged potential duplicate record (92% match)',
        target: 'AB-2026-04910 / AB-2026-05089',
        timestamp: now.subtract(const Duration(hours: 2)),
      ),
      SystemActivityLog(
        id: 'act-3',
        actor: 'System Guard',
        action: 'Verified QR aid distribution log (AID-301)',
        target: 'Hope Kitchen Network',
        timestamp: now.subtract(const Duration(hours: 5)),
      ),
    ];

    opportunities = [
      OpportunityItem(
        id: 'opp-01',
        title: 'Emergency University & Vocational Tuition Grant 2026',
        organizationName: 'BrightFuture Learning Hub',
        category: 'Education & Scholarships',
        description:
            'Covers semester fees, digital study tablets, and transport stipend for displaced youth aged 16–26.',
        applicationUrl: 'https://accessbridge.example.org/opportunities/tuition-grant',
        deadline: now.add(const Duration(days: 18)),
        supportsStatusTracking: true,
        applicationStatus: OpportunityApplicationStatus.notStarted,
        eligibilitySummary:
            'Registered beneficiary with valid AccessBridge Reference Number.',
      ),
      OpportunityItem(
        id: 'opp-02',
        title: 'Inclusive Assistive Technology & Mobility Voucher',
        organizationName: 'Mobility & Inclusion Partners',
        category: 'Accessibility Support',
        description:
            'Provides custom wheelchairs, hearing aids, or screen-reader devices for eligible household members.',
        applicationUrl: 'https://accessbridge.example.org/opportunities/assistive-voucher',
        deadline: now.add(const Duration(days: 11)),
        supportsStatusTracking: true,
        applicationStatus: OpportunityApplicationStatus.underReview,
        eligibilitySummary: 'Verified medical or disability assessment.',
        lastStatusSyncedAt: now.subtract(const Duration(hours: 4)),
      ),
      OpportunityItem(
        id: 'opp-03',
        title: 'Remote Digital Skills & Livelihood Bootcamp',
        organizationName: 'Community Resilience Fund',
        category: 'Livelihoods & Training',
        description:
            '8-week Arabic/English training with solar charging kits and micro-stipend upon completion.',
        applicationUrl: 'https://accessbridge.example.org/opportunities/digital-bootcamp',
        deadline: now.add(const Duration(days: 25)),
        supportsStatusTracking: false,
        applicationStatus: OpportunityApplicationStatus.notStarted,
        eligibilitySummary: 'External partner portal — no automatic status sync.',
      ),
    ];

    notifications = [
      AppNotificationItem(
        id: 'ntf-1',
        title: 'Healthcare Referral Scheduled',
        body:
            'ReliefCare Medical & Aid scheduled SR-2026-201 for tomorrow at 10:30 AM (Clinic Room 2).',
        category: 'service_request',
        createdAt: now.subtract(const Duration(hours: 2)),
        isRead: false,
        deepLinkRoute: '/service-requests/sr-201',
      ),
      AppNotificationItem(
        id: 'ntf-2',
        title: 'Need Update: Medication Refill In Progress',
        body:
            'Your critical medical need ND-2026-101 is being prepared for pickup at Al-Amal Shelter.',
        category: 'need',
        createdAt: now.subtract(const Duration(hours: 6)),
        isRead: false,
        deepLinkRoute: '/needs/nd-101',
      ),
      AppNotificationItem(
        id: 'ntf-3',
        title: 'Aid Delivery Verified',
        body:
            'Family Food Parcel from Hope Kitchen Network was recorded in your Aid History.',
        category: 'aid',
        createdAt: now.subtract(const Duration(days: 3)),
        isRead: true,
        deepLinkRoute: '/aid-history',
      ),
      AppNotificationItem(
        id: 'ntf-4',
        title: 'New Opportunity Available',
        body:
            'Emergency University & Vocational Tuition Grant 2026 is now open for applications.',
        category: 'opportunity',
        createdAt: now.subtract(const Duration(days: 4)),
        isRead: false,
        deepLinkRoute: '/opportunities',
      ),
    ];

    // Strictly Shelters and Authorized Service Facilities ONLY.
    // NEVER beneficiary residential or tent coordinates.
    mapLocations = const [
      AuthorizedMapLocation(
        id: 'loc-1',
        name: 'Al-Amal Community Shelter (North)',
        type: MapLocationType.shelter,
        latitude: 31.9074,
        longitude: 35.2044,
        districtLabel: 'North District — Authorized Shelter Zone',
        operatingHours: '24/7 Reception & Registration Desk',
        servicesOffered: [
          'Family Shelter Intake',
          'Potable Water Point',
          'First Aid Station',
          'Accessible Washrooms',
        ],
        isAuthorizedFacility: true,
        contactPhone: '+970 59 730 1122',
        capacityNote: '156 / 180 families registered',
        accessibilityNote: 'Step-free ramp & tactile signage at main gate',
      ),
      AuthorizedMapLocation(
        id: 'loc-2',
        name: 'ReliefCare Primary Health Clinic',
        type: MapLocationType.healthcare,
        latitude: 31.9032,
        longitude: 35.2115,
        districtLabel: 'Central Medical Corridor',
        operatingHours: 'Daily 08:00 – 18:00 (Emergency on-call)',
        servicesOffered: [
          'Primary Healthcare',
          'Chronic Medication Refill',
          'Maternal & Pediatric Care',
        ],
        isAuthorizedFacility: true,
        contactPhone: '+970 59 811 2001',
        accessibilityNote: 'Wheelchair entrance & priority seating',
      ),
      AuthorizedMapLocation(
        id: 'loc-3',
        name: 'BrightFuture Learning Hub',
        type: MapLocationType.education,
        latitude: 31.8985,
        longitude: 35.2008,
        districtLabel: 'Central District — Education Annex',
        operatingHours: 'Sun – Thu 08:30 – 15:30',
        servicesOffered: [
          'Catch-up Classes (Grades 1–12)',
          'School Kits',
          'Youth Digital Access',
        ],
        isAuthorizedFacility: true,
        accessibilityNote: 'Ground-floor classrooms',
      ),
      AuthorizedMapLocation(
        id: 'loc-4',
        name: 'Civic Legal Aid & Registry Desk',
        type: MapLocationType.legal,
        latitude: 31.9112,
        longitude: 35.1976,
        districtLabel: 'Civic Services Square',
        operatingHours: 'Sun – Thu 09:00 – 14:30',
        servicesOffered: [
          'Civil ID Replacement Guidance',
          'Housing & Tenancy Rights',
          'Confidential Legal Consultations',
        ],
        isAuthorizedFacility: true,
      ),
      AuthorizedMapLocation(
        id: 'loc-5',
        name: 'SafeSpace Psychosocial Support Center',
        type: MapLocationType.psychological,
        latitude: 31.9010,
        longitude: 35.2170,
        districtLabel: 'East Community Wing',
        operatingHours: 'Sat – Thu 09:00 – 17:00',
        servicesOffered: [
          'Individual Counseling',
          'Child Friendly Space',
          'Caregiver Support Groups',
        ],
        isAuthorizedFacility: true,
        accessibilityNote: 'Private sound-insulated counseling rooms',
      ),
      AuthorizedMapLocation(
        id: 'loc-6',
        name: 'Mobility & Inclusion Accessibility Hub',
        type: MapLocationType.accessibility,
        latitude: 31.8942,
        longitude: 35.2091,
        districtLabel: 'South District — Al-Noor Annex',
        operatingHours: 'Sun – Thu 08:30 – 16:00',
        servicesOffered: [
          'Wheelchair & Cane Repair',
          'Physiotherapy Assessment',
          'Sign-Language Interpretation Desk',
        ],
        isAuthorizedFacility: true,
        accessibilityNote: 'Fully accessible facility & accessible shuttle point',
      ),
      AuthorizedMapLocation(
        id: 'loc-7',
        name: 'Al-Noor Family Center (South)',
        type: MapLocationType.shelter,
        latitude: 31.8915,
        longitude: 35.2055,
        districtLabel: 'South District — Authorized Shelter Zone',
        operatingHours: '24/7 Shelter Coordination',
        servicesOffered: [
          'Emergency Shelter',
          'Nutrition & Infant Care Desk',
          'Aid Distribution Point',
        ],
        isAuthorizedFacility: true,
        capacityNote: '164 / 210 families registered',
      ),
    ];

    activeQrToken = BeneficiaryQrToken(
      beneficiaryRef: beneficiaryProfile.referenceNumber,
      beneficiaryName: beneficiaryProfile.fullName,
      shelterName: beneficiaryProfile.shelterName,
      token: 'ABQR:V1:AB-2026-04829:VALID:${now.millisecondsSinceEpoch}',
      issuedAt: now,
      expiresAt: now.add(const Duration(minutes: 15)),
    );
  }

  String generateRef(String prefix) {
    final rand = Random();
    final digits = 1000 + rand.nextInt(9000);
    final letters = String.fromCharCodes([
      65 + rand.nextInt(26),
      65 + rand.nextInt(26),
    ]);
    return '$prefix-$digits-$letters';
  }
}
