import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../core/errors/error_mapper.dart';
import '../../core/network/auth_interceptor.dart';
import '../../features/shared/api/feature_api_endpoints.dart';
import '../../features/shared/extensions/user_role_permissions.dart';
import '../models/feature_models.dart';
import '../models/user_role.dart';
import '../providers/app_providers.dart';
import 'demo_fallback_data.dart';

/// Controls whether non-production builds may fall back to the clearly labeled
/// Integration Preview Adapter when a backend endpoint is unreachable or not yet deployed.
///
/// Strictly `false` in `AppEnvironment.production` so production NEVER fabricates data.
final allowIntegrationAdapterFallbackProvider = Provider<bool>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.isProduction) return false;
  return const bool.fromEnvironment(
    'ALLOW_INTEGRATION_PREVIEW_FALLBACK',
    defaultValue: true,
  );
});

/// Shared feature repository integrated directly with Agent 1's [DioClient]
/// (`dioClientProvider`) and [AppConfig] (`appConfigProvider`).
///
/// Every call invokes the real REST endpoint first. Only when an endpoint is
/// unavailable (network error / timeout / 404 unimplemented) AND
/// `allowPreviewFallback` is true (strictly non-production) does it delegate to
/// the clearly labeled [DemoFallbackStore] and mark `ApiResult.isDemoFallback = true`
/// alongside the exact missing endpoint path in `ApiResult.notice`.
class AccessBridgeRepository {
  AccessBridgeRepository({
    required this.dio,
    required this.config,
    bool? allowPreviewFallback,
    DemoFallbackStore? demoStore,
  }) : _allowPreviewFallback =
           config.isProduction ? false : (allowPreviewFallback ?? true),
       _demo = demoStore ?? DemoFallbackStore();

  final Dio dio;
  final AppConfig config;
  final bool _allowPreviewFallback;
  final DemoFallbackStore _demo;

  bool _canUsePreviewAdapter(Object error) {
    if (config.isProduction || !_allowPreviewFallback) return false;
    final mapped = ErrorMapper.fromObject(error);
    return mapped is NetworkException ||
        mapped is NotFoundException ||
        mapped is ConfigurationException;
  }

  Future<ApiResult<T>> _withBackendOrPreviewAdapter<T>({
    required String endpointLabel,
    required Future<T> Function() remoteCall,
    required T Function() previewAdapter,
  }) async {
    try {
      final result = await remoteCall();
      return ApiResult<T>(data: result);
    } catch (error) {
      if (_canUsePreviewAdapter(error)) {
        return ApiResult<T>(
          data: previewAdapter(),
          isDemoFallback: true,
          notice:
              '$endpointLabel — ${ErrorMapper.fromObject(error).message}',
        );
      }
      throw ErrorMapper.fromObject(error);
    }
  }

  // ---------------------------------------------------------------------------
  // 1. BENEFICIARY DASHBOARD & 2. BENEFICIARY REGISTRATION
  // ---------------------------------------------------------------------------

  Future<ApiResult<BeneficiaryDashboardData>> fetchBeneficiaryDashboard() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.beneficiaryDashboard}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.beneficiaryDashboard,
        );
        final json = response.data ?? const <String, dynamic>{};
        final profile = BeneficiaryProfile.fromJson(
          (json['profile'] as Map<String, dynamic>?) ?? const {},
        );
        final needsList = ((json['needs'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(NeedItem.fromJson)
            .toList(growable: false);
        final reqList = ((json['service_requests'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestItem.fromJson)
            .toList(growable: false);
        final aidList = ((json['aid_history'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AidDistributionRecord.fromJson)
            .toList(growable: false);
        final unread = (json['unread_notifications'] as num?)?.toInt() ?? 0;

        return BeneficiaryDashboardData(
          profile: profile,
          needs: needsList,
          serviceRequests: reqList,
          aidHistory: aidList,
          unreadNotifications: unread,
        );
      },
      previewAdapter: () => BeneficiaryDashboardData(
        profile: _demo.beneficiaryProfile,
        needs: _demo.needs
            .where(
              (n) =>
                  n.beneficiaryRef == _demo.beneficiaryProfile.referenceNumber,
            )
            .toList(growable: false),
        serviceRequests: List<ServiceRequestItem>.unmodifiable(
          _demo.serviceRequests,
        ),
        aidHistory: List<AidDistributionRecord>.unmodifiable(_demo.aidHistory),
        unreadNotifications: _demo.notifications.where((n) => !n.isRead).length,
      ),
    );
  }

  Future<ApiResult<List<ShelterInfo>>> fetchShelters() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.shelters}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(FeatureApiEndpoints.shelters);
        final list = _extractList(response.data);
        return list
            .map(
              (j) => ShelterInfo(
                id: (j['id'] ?? '').toString(),
                name: (j['name'] ?? '').toString(),
                region: (j['region'] ?? '').toString(),
                capacityFamilies:
                    (j['capacity_families'] as num?)?.toInt() ?? 0,
                registeredFamiliesCount:
                    (j['registered_families_count'] as num?)?.toInt() ?? 0,
                managerName: (j['manager_name'] ?? '').toString(),
                contactPhone: (j['contact_phone'] ?? '').toString(),
                availableUtilities: ((j['utilities'] as List?) ?? const [])
                    .map((e) => e.toString())
                    .toList(growable: false),
              ),
            )
            .toList(growable: false);
      },
      previewAdapter: () => List<ShelterInfo>.unmodifiable(_demo.shelters),
    );
  }

  Future<ApiResult<BeneficiaryProfile>> registerBeneficiary(
    BeneficiaryRegistrationPayload payload,
  ) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.beneficiaryRegister}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.beneficiaryRegister,
          data: payload.toJson(),
        );
        final data = response.data ?? const <String, dynamic>{};
        return BeneficiaryProfile.fromJson(
          (data['beneficiary'] as Map<String, dynamic>?) ?? data,
        );
      },
      previewAdapter: () {
        final ref = _demo.generateRef('AB-2026');
        final created = BeneficiaryProfile(
          id: 'ben-${DateTime.now().millisecondsSinceEpoch}',
          referenceNumber: ref,
          fullName: payload.headOfHouseholdName,
          familyName: payload.familyName,
          householdSize: payload.householdMembers.length + 1,
          shelterId: payload.shelterId,
          shelterName: payload.shelterName,
          phone: payload.hasContactInfo ? payload.phone : null,
          alternativeContact:
              payload.hasContactInfo ? payload.alternativeContact : null,
          householdMembers: payload.householdMembers,
          consent: payload.consent,
          verifiedAt: DateTime.now(),
        );
        _demo.beneficiaryProfile = created;
        _demo.registeredFamilies.insert(
          0,
          RegisteredFamilySummary(
            beneficiaryRef: ref,
            familyName: payload.familyName,
            headOfHousehold: payload.headOfHouseholdName,
            memberCount: created.householdSize,
            openNeedsCount: payload.selectedNeeds.length,
            hasUrgentCase: false,
            registeredAt: DateTime.now(),
          ),
        );
        for (final category in payload.selectedNeeds) {
          _demo.needs.insert(
            0,
            NeedItem(
              id: 'nd-${DateTime.now().microsecondsSinceEpoch}',
              referenceCode: _demo.generateRef('ND'),
              category: category,
              urgency: UrgencyLevel.medium,
              description: payload.specialNotes?.isNotEmpty == true
                  ? payload.specialNotes!
                  : 'Registered during family intake (${category.labelEn}).',
              status: RequestStatus.submitted,
              createdAt: DateTime.now(),
              beneficiaryRef: ref,
              shelterName: payload.shelterName,
            ),
          );
        }
        return created;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 3. NEEDS MANAGEMENT
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<NeedItem>>> fetchNeeds({NeedCategory? category}) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.needs}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.needs,
          queryParameters: {
            if (category != null) 'category': category.wireValue,
          },
        );
        return _extractList(
          response.data,
        ).map(NeedItem.fromJson).toList(growable: false);
      },
      previewAdapter: () {
        final filtered = category == null
            ? _demo.needs
            : _demo.needs.where((n) => n.category == category);
        return filtered.toList(growable: false);
      },
    );
  }

  Future<ApiResult<NeedItem?>> fetchNeedById(String id) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.needDetail(id)}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.needDetail(id),
        );
        return response.data == null ? null : NeedItem.fromJson(response.data!);
      },
      previewAdapter: () {
        for (final item in _demo.needs) {
          if (item.id == id) return item;
        }
        return null;
      },
    );
  }

  Future<ApiResult<NeedItem>> createNeed({
    required NeedCategory category,
    required UrgencyLevel urgency,
    required String description,
    List<DocumentAttachment> attachments = const [],
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.needs}',
      remoteCall: () async {
        final hasLocalFiles = attachments.any(
          (a) => a.path != null && a.path!.isNotEmpty,
        );
        final dynamic body;
        if (hasLocalFiles) {
          final formData = FormData.fromMap({
            'category': category.wireValue,
            'urgency': urgency.wireValue,
            'description': description,
          });
          for (final file in attachments) {
            if (file.path != null && file.path!.isNotEmpty) {
              formData.files.add(
                MapEntry(
                  'attachments',
                  await MultipartFile.fromFile(
                    file.path!,
                    filename: file.name,
                  ),
                ),
              );
            }
          }
          body = formData;
        } else {
          body = {
            'category': category.wireValue,
            'urgency': urgency.wireValue,
            'description': description,
            'attachments': attachments.map((a) => a.toJson()).toList(),
          };
        }
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.needs,
          data: body,
        );
        return NeedItem.fromJson(response.data ?? const {});
      },
      previewAdapter: () {
        final created = NeedItem(
          id: 'nd-${DateTime.now().millisecondsSinceEpoch}',
          referenceCode: _demo.generateRef('ND'),
          category: category,
          urgency: urgency,
          description: description,
          status: RequestStatus.submitted,
          createdAt: DateTime.now(),
          beneficiaryRef: _demo.beneficiaryProfile.referenceNumber,
          shelterName: _demo.beneficiaryProfile.shelterName,
          attachments: attachments,
        );
        _demo.needs.insert(0, created);
        return created;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 4. SERVICE REQUESTS
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<ServiceRequestItem>>> fetchServiceRequests({
    ServiceRequestCategory? category,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.serviceRequests}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.serviceRequests,
          queryParameters: {
            if (category != null) 'category': category.wireValue,
          },
        );
        return _extractList(
          response.data,
        ).map(ServiceRequestItem.fromJson).toList(growable: false);
      },
      previewAdapter: () {
        final filtered = category == null
            ? _demo.serviceRequests
            : _demo.serviceRequests.where((r) => r.category == category);
        return filtered.toList(growable: false);
      },
    );
  }

  Future<ApiResult<ServiceRequestItem?>> fetchServiceRequestById(String id) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.serviceRequestDetail(id)}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.serviceRequestDetail(id),
        );
        return response.data == null
            ? null
            : ServiceRequestItem.fromJson(response.data!);
      },
      previewAdapter: () {
        for (final item in _demo.serviceRequests) {
          if (item.id == id) return item;
        }
        return null;
      },
    );
  }

  Future<ApiResult<ServiceRequestItem>> createServiceRequest({
    required ServiceRequestCategory category,
    required String title,
    required String description,
    required UrgencyLevel urgency,
    String? shelterName,
    List<DocumentAttachment> attachments = const [],
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.serviceRequests}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.serviceRequests,
          data: {
            'category': category.wireValue,
            'title': title,
            'description': description,
            'urgency': urgency.wireValue,
            'shelter_name': ?shelterName,
            'attachments': attachments.map((a) => a.toJson()).toList(),
          },
        );
        return ServiceRequestItem.fromJson(response.data ?? const {});
      },
      previewAdapter: () {
        final created = ServiceRequestItem(
          id: 'sr-${DateTime.now().millisecondsSinceEpoch}',
          referenceCode: _demo.generateRef('SR'),
          category: category,
          title: title,
          description: description,
          urgency: urgency,
          status: RequestStatus.submitted,
          createdAt: DateTime.now(),
          shelterName: shelterName ?? _demo.beneficiaryProfile.shelterName,
          attachments: attachments,
        );
        _demo.serviceRequests.insert(0, created);
        return created;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 5. CONFIDENTIAL COMPLAINTS (STRICT ANONYMITY + RBAC GUARD)
  // ---------------------------------------------------------------------------

  /// Submits a strictly anonymous complaint using Core's `AuthInterceptor.skipAuthKey`
  /// so no Bearer token or personal identity header is ever sent.
  Future<ApiResult<ComplaintReceipt>> submitAnonymousComplaint({
    required String category,
    required String description,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.anonymousComplaints}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.anonymousComplaints,
          data: {
            'category': category,
            'description': description,
            'anonymous': true,
          },
          options: Options(
            extra: const <String, dynamic>{
              AuthInterceptor.skipAuthKey: true,
              AuthInterceptor.skipAuthRefreshKey: true,
            },
          ),
        );
        return ComplaintReceipt.fromJson(response.data ?? const {});
      },
      previewAdapter: () {
        final ref = _demo.generateRef('CMP');
        final now = DateTime.now();
        _demo.complaints.insert(
          0,
          ConfidentialComplaintCase(
            trackingReference: ref,
            category: category,
            description: description,
            status: ComplaintStatus.received,
            submittedAt: now,
            statusNote:
                'Received anonymously. No personal identity was recorded. Safeguarding review pending.',
          ),
        );
        return ComplaintReceipt(
          trackingReference: ref,
          status: ComplaintStatus.received,
          submittedAt: now,
          category: category,
        );
      },
    );
  }

  Future<ApiResult<ComplaintTrackingInfo?>> trackAnonymousComplaint(
    String trackingReference,
  ) {
    final normalized = trackingReference.trim().toUpperCase();
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.trackComplaint(normalized)}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.trackComplaint(normalized),
          options: Options(
            extra: const <String, dynamic>{
              AuthInterceptor.skipAuthKey: true,
              AuthInterceptor.skipAuthRefreshKey: true,
            },
          ),
        );
        if (response.data == null) return null;
        return ComplaintTrackingInfo.fromJson(response.data!);
      },
      previewAdapter: () {
        for (final c in _demo.complaints) {
          if (c.trackingReference.toUpperCase() == normalized) {
            return ComplaintTrackingInfo(
              trackingReference: c.trackingReference,
              category: c.category,
              status: c.status,
              submittedAt: c.submittedAt,
              lastUpdatedAt: c.submittedAt,
              publicStatusNote: c.statusNote,
            );
          }
        }
        return null;
      },
    );
  }

  Future<ApiResult<List<ConfidentialComplaintCase>>>
  fetchAuthorizedConfidentialQueue(UserRole role) async {
    if (!role.canReviewConfidentialComplaints) {
      throw const ForbiddenException(
        message:
            'Confidential complaints are strictly restricted to authorized oversight officers.',
      );
    }

    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.confidentialComplaintQueue}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.confidentialComplaintQueue,
        );
        return _extractList(response.data)
            .map(
              (j) => ConfidentialComplaintCase(
                trackingReference: (j['tracking_reference'] ?? '').toString(),
                category: (j['category'] ?? '').toString(),
                description: (j['description'] ?? '').toString(),
                status: ComplaintStatus.fromWire(j['status'] as String?),
                submittedAt:
                    DateTime.tryParse((j['submitted_at'] ?? '').toString()) ??
                    DateTime.now(),
                statusNote: (j['status_note'] ?? '').toString(),
              ),
            )
            .toList(growable: false);
      },
      previewAdapter: () =>
          List<ConfidentialComplaintCase>.unmodifiable(_demo.complaints),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. ORGANIZATION DASHBOARD
  // ---------------------------------------------------------------------------

  Future<ApiResult<OrganizationDashboardData>> fetchOrganizationDashboard() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.organizationDashboard}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.organizationDashboard,
        );
        final json = response.data ?? const <String, dynamic>{};
        return OrganizationDashboardData(
          profile: _demo.orgProfile,
          incomingReferrals: ((json['referrals'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(
                (j) => IncomingReferral(
                  id: (j['id'] ?? '').toString(),
                  beneficiaryRef: (j['beneficiary_ref'] ?? '').toString(),
                  serviceCategory: ServiceRequestCategory.fromWire(
                    j['category'] as String?,
                  ),
                  urgency: UrgencyLevel.fromWire(j['urgency'] as String?),
                  shelterName: (j['shelter_name'] ?? '').toString(),
                  summary: (j['summary'] ?? '').toString(),
                  status: RequestStatus.fromWire(j['status'] as String?),
                  referredAt:
                      DateTime.tryParse((j['referred_at'] ?? '').toString()) ??
                      DateTime.now(),
                ),
              )
              .toList(growable: false),
          uncoveredNeeds: ((json['uncovered_needs'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(NeedItem.fromJson)
              .toList(growable: false),
          services: _demo.orgServices,
          aidDistributions: ((json['aid_distributions'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(AidDistributionRecord.fromJson)
              .toList(growable: false),
          coverageStats: _demo.coverageStats,
        );
      },
      previewAdapter: () => OrganizationDashboardData(
        profile: _demo.orgProfile,
        incomingReferrals: List<IncomingReferral>.unmodifiable(
          _demo.incomingReferrals,
        ),
        uncoveredNeeds: _demo.needs
            .where((n) => n.assignedOrganization == null && n.status.isOpen)
            .toList(growable: false),
        services: List<OrganizationServiceItem>.unmodifiable(_demo.orgServices),
        aidDistributions: List<AidDistributionRecord>.unmodifiable(
          _demo.aidHistory,
        ),
        coverageStats: List<CoverageStat>.unmodifiable(_demo.coverageStats),
      ),
    );
  }

  Future<ApiResult<void>> updateReferralStatus({
    required String referralId,
    required RequestStatus newStatus,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'PATCH ${FeatureApiEndpoints.referralAction(referralId)}',
      remoteCall: () async {
        await dio.patch<void>(
          FeatureApiEndpoints.referralAction(referralId),
          data: {'status': newStatus.wireValue},
        );
      },
      previewAdapter: () {
        final idx = _demo.incomingReferrals.indexWhere(
          (r) => r.id == referralId,
        );
        if (idx != -1) {
          _demo.incomingReferrals[idx] = _demo.incomingReferrals[idx].copyWith(
            status: newStatus,
          );
        }
      },
    );
  }

  Future<ApiResult<void>> claimUncoveredNeed(String needId) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.claimNeed(needId)}',
      remoteCall: () async {
        await dio.post<void>(FeatureApiEndpoints.claimNeed(needId));
      },
      previewAdapter: () {
        final idx = _demo.needs.indexWhere((n) => n.id == needId);
        if (idx != -1) {
          _demo.needs[idx] = _demo.needs[idx].copyWith(
            status: RequestStatus.inProgress,
            assignedOrganization: _demo.orgProfile.name,
            updatedAt: DateTime.now(),
          );
        }
      },
    );
  }

  Future<ApiResult<void>> toggleOrganizationService(
    String serviceId,
    bool isAvailable,
  ) {
    return _withBackendOrPreviewAdapter(
      endpointLabel:
          'PATCH ${FeatureApiEndpoints.organizationServiceToggle(serviceId)}',
      remoteCall: () async {
        await dio.patch<void>(
          FeatureApiEndpoints.organizationServiceToggle(serviceId),
          data: {'is_available': isAvailable},
        );
      },
      previewAdapter: () {
        final idx = _demo.orgServices.indexWhere((s) => s.id == serviceId);
        if (idx != -1) {
          _demo.orgServices[idx] = _demo.orgServices[idx].copyWith(
            isAvailable: isAvailable,
          );
        }
      },
    );
  }

  Future<ApiResult<AidDistributionRecord>> recordAidDistribution({
    required String beneficiaryRef,
    required String aidType,
    required String quantitySummary,
    required String shelterName,
    String? notes,
    bool verifiedByQr = false,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.aidDistributions}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.aidDistributions,
          data: {
            'beneficiary_ref': beneficiaryRef,
            'aid_type': aidType,
            'quantity_summary': quantitySummary,
            'shelter_name': shelterName,
            'verified_by_qr': verifiedByQr,
            if (notes != null && notes.isNotEmpty) 'notes': notes,
          },
        );
        return AidDistributionRecord.fromJson(response.data ?? const {});
      },
      previewAdapter: () {
        final record = AidDistributionRecord(
          id: 'aid-${DateTime.now().millisecondsSinceEpoch}',
          beneficiaryRef: beneficiaryRef,
          beneficiaryLabel: 'Beneficiary $beneficiaryRef',
          aidType: aidType,
          quantitySummary: quantitySummary,
          organizationName: _demo.orgProfile.name,
          shelterName: shelterName,
          distributedAt: DateTime.now(),
          verifiedByQr: verifiedByQr,
          notes: notes,
        );
        _demo.aidHistory.insert(0, record);
        return record;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 7. SHELTER MANAGER DASHBOARD
  // ---------------------------------------------------------------------------

  Future<ApiResult<ShelterManagerDashboardData>>
  fetchShelterManagerDashboard() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.shelterManagerDashboard}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.shelterManagerDashboard,
        );
        final json = response.data ?? const <String, dynamic>{};
        return ShelterManagerDashboardData(
          shelter: _demo.shelters.first,
          families: _demo.registeredFamilies,
          totalNeedsCount:
              (json['total_needs_count'] as num?)?.toInt() ??
              _demo.needs.length,
          urgentCases: ((json['urgent_cases'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(NeedItem.fromJson)
              .toList(growable: false),
          potentialDuplicates: _demo.duplicateAlerts,
          aidDistributions: ((json['aid_distributions'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(AidDistributionRecord.fromJson)
              .toList(growable: false),
          fieldVisits: _demo.fieldVisits,
        );
      },
      previewAdapter: () => ShelterManagerDashboardData(
        shelter: _demo.shelters.first,
        families: List<RegisteredFamilySummary>.unmodifiable(
          _demo.registeredFamilies,
        ),
        totalNeedsCount: _demo.needs.length,
        urgentCases: _demo.needs
            .where(
              (n) =>
                  n.urgency == UrgencyLevel.critical ||
                  n.urgency == UrgencyLevel.high,
            )
            .toList(growable: false),
        potentialDuplicates: List<DuplicateAlert>.unmodifiable(
          _demo.duplicateAlerts,
        ),
        aidDistributions: List<AidDistributionRecord>.unmodifiable(
          _demo.aidHistory,
        ),
        fieldVisits: List<FieldVisitRequest>.unmodifiable(_demo.fieldVisits),
      ),
    );
  }

  Future<ApiResult<void>> resolveDuplicate({
    required String duplicateId,
    required String resolution,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel:
          'POST ${FeatureApiEndpoints.resolveDuplicate(duplicateId)}',
      remoteCall: () async {
        await dio.post<void>(
          FeatureApiEndpoints.resolveDuplicate(duplicateId),
          data: {'resolution': resolution},
        );
      },
      previewAdapter: () {
        final idx = _demo.duplicateAlerts.indexWhere(
          (d) => d.id == duplicateId,
        );
        if (idx != -1) {
          _demo.duplicateAlerts[idx] = _demo.duplicateAlerts[idx].copyWith(
            resolvedAction: resolution,
          );
        }
      },
    );
  }

  Future<ApiResult<FieldVisitRequest>> createFieldVisitRequest({
    required String shelterName,
    required String organizationName,
    required String purpose,
    required DateTime requestedDate,
    required int teamSize,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.fieldVisitRequests}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.fieldVisitRequests,
          data: {
            'shelter_name': shelterName,
            'organization_name': organizationName,
            'purpose': purpose,
            'requested_date': requestedDate.toIso8601String(),
            'team_size': teamSize,
          },
        );
        final j = response.data ?? const {};
        return FieldVisitRequest(
          id: (j['id'] ?? '').toString(),
          shelterName: (j['shelter_name'] ?? shelterName).toString(),
          organizationName:
              (j['organization_name'] ?? organizationName).toString(),
          purpose: (j['purpose'] ?? purpose).toString(),
          requestedDate: requestedDate,
          status: FieldVisitStatus.fromWire(j['status'] as String?),
          teamSize: teamSize,
        );
      },
      previewAdapter: () {
        final visit = FieldVisitRequest(
          id: 'fv-${DateTime.now().millisecondsSinceEpoch}',
          shelterName: shelterName,
          organizationName: organizationName,
          purpose: purpose,
          requestedDate: requestedDate,
          status: FieldVisitStatus.pending,
          teamSize: teamSize,
        );
        _demo.fieldVisits.insert(0, visit);
        return visit;
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 8. SUPER ADMIN DASHBOARD
  // ---------------------------------------------------------------------------

  Future<ApiResult<SuperAdminDashboardData>> fetchSuperAdminDashboard() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.superAdminDashboard}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.superAdminDashboard,
        );
        final j = response.data ?? const <String, dynamic>{};
        return SuperAdminDashboardData(
          totalBeneficiaries:
              (j['total_beneficiaries'] as num?)?.toInt() ?? 452,
          totalOrganizations:
              (j['total_organizations'] as num?)?.toInt() ??
              _demo.adminOrganizations.length,
          totalShelters:
              (j['total_shelters'] as num?)?.toInt() ?? _demo.shelters.length,
          openUrgentNeeds: (j['open_urgent_needs'] as num?)?.toInt() ?? 14,
          coverageRatePercent:
              (j['coverage_rate_percent'] as num?)?.toInt() ?? 78,
          organizations: _demo.adminOrganizations,
          shelters: _demo.shelters,
          users: _demo.adminUsers,
          pendingFieldVisits: _demo.fieldVisits,
          coverageGaps: _demo.coverageGaps,
          recentActivity: _demo.systemActivity,
        );
      },
      previewAdapter: () => SuperAdminDashboardData(
        totalBeneficiaries: 452,
        totalOrganizations: _demo.adminOrganizations.length,
        totalShelters: _demo.shelters.length,
        openUrgentNeeds: _demo.needs
            .where(
              (n) =>
                  n.status.isOpen &&
                  (n.urgency == UrgencyLevel.critical ||
                      n.urgency == UrgencyLevel.high),
            )
            .length,
        coverageRatePercent: 78,
        organizations: List<OrganizationSummary>.unmodifiable(
          _demo.adminOrganizations,
        ),
        shelters: List<ShelterInfo>.unmodifiable(_demo.shelters),
        users: List<SystemUserSummary>.unmodifiable(_demo.adminUsers),
        pendingFieldVisits: List<FieldVisitRequest>.unmodifiable(
          _demo.fieldVisits,
        ),
        coverageGaps: List<CoverageGapItem>.unmodifiable(_demo.coverageGaps),
        recentActivity: List<SystemActivityLog>.unmodifiable(
          _demo.systemActivity,
        ),
      ),
    );
  }

  Future<ApiResult<void>> decideFieldVisit({
    required String visitId,
    required bool approve,
    String? note,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.fieldVisitDecision(visitId)}',
      remoteCall: () async {
        await dio.post<void>(
          FeatureApiEndpoints.fieldVisitDecision(visitId),
          data: {
            'decision': approve ? 'approved' : 'rejected',
            if (note != null && note.isNotEmpty) 'note': note,
          },
        );
      },
      previewAdapter: () {
        final idx = _demo.fieldVisits.indexWhere((v) => v.id == visitId);
        if (idx != -1) {
          _demo.fieldVisits[idx] = _demo.fieldVisits[idx].copyWith(
            status: approve
                ? FieldVisitStatus.approved
                : FieldVisitStatus.rejected,
            reviewNote: note,
          );
          _demo.systemActivity.insert(
            0,
            SystemActivityLog(
              id: 'act-${DateTime.now().millisecondsSinceEpoch}',
              actor: 'Super Admin',
              action: approve
                  ? 'Approved field visit ${_demo.fieldVisits[idx].id}'
                  : 'Rejected field visit ${_demo.fieldVisits[idx].id}',
              target: _demo.fieldVisits[idx].shelterName,
              timestamp: DateTime.now(),
            ),
          );
        }
      },
    );
  }

  Future<ApiResult<void>> updateOrganizationStatus({
    required String organizationId,
    required String status,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel:
          'PATCH ${FeatureApiEndpoints.organizationStatus(organizationId)}',
      remoteCall: () async {
        await dio.patch<void>(
          FeatureApiEndpoints.organizationStatus(organizationId),
          data: {'status': status},
        );
      },
      previewAdapter: () {
        final idx = _demo.adminOrganizations.indexWhere(
          (o) => o.id == organizationId,
        );
        if (idx != -1) {
          _demo.adminOrganizations[idx] = _demo.adminOrganizations[idx]
              .copyWith(status: status);
        }
      },
    );
  }

  Future<ApiResult<void>> toggleUserVerification(
    String userId,
    bool isVerified,
  ) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'PATCH ${FeatureApiEndpoints.userVerification(userId)}',
      remoteCall: () async {
        await dio.patch<void>(
          FeatureApiEndpoints.userVerification(userId),
          data: {'is_verified': isVerified},
        );
      },
      previewAdapter: () {
        final idx = _demo.adminUsers.indexWhere((u) => u.id == userId);
        if (idx != -1) {
          _demo.adminUsers[idx] = _demo.adminUsers[idx].copyWith(
            isVerified: isVerified,
          );
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 9. OPPORTUNITIES (NEVER CLAIMS SUBMITTED WITHOUT BACKEND CONFIRMATION)
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<OpportunityItem>>> fetchOpportunities() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.opportunities}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.opportunities,
        );
        return _extractList(response.data)
            .map(
              (j) => OpportunityItem(
                id: (j['id'] ?? '').toString(),
                title: (j['title'] ?? '').toString(),
                organizationName: (j['organization_name'] ?? '').toString(),
                category: (j['category'] ?? '').toString(),
                description: (j['description'] ?? '').toString(),
                applicationUrl: (j['application_url'] ?? '').toString(),
                deadline:
                    DateTime.tryParse((j['deadline'] ?? '').toString()) ??
                    DateTime.now().add(const Duration(days: 14)),
                supportsStatusTracking:
                    (j['supports_status_tracking'] ?? false) == true,
                applicationStatus: OpportunityApplicationStatus.fromWire(
                  j['application_status'] as String?,
                ),
                eligibilitySummary: j['eligibility_summary'] as String?,
              ),
            )
            .toList(growable: false);
      },
      previewAdapter: () =>
          List<OpportunityItem>.unmodifiable(_demo.opportunities),
    );
  }

  Future<ApiResult<OpportunityItem?>> recordOpportunityLinkOpened(
    String opportunityId,
  ) {
    return _withBackendOrPreviewAdapter(
      endpointLabel:
          'POST ${FeatureApiEndpoints.opportunityIntent(opportunityId)}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.opportunityIntent(opportunityId),
          data: {'event': 'external_link_opened'},
        );
        final j = response.data;
        if (j == null) return null;
        return OpportunityItem(
          id: (j['id'] ?? opportunityId).toString(),
          title: (j['title'] ?? '').toString(),
          organizationName: (j['organization_name'] ?? '').toString(),
          category: (j['category'] ?? '').toString(),
          description: (j['description'] ?? '').toString(),
          applicationUrl: (j['application_url'] ?? '').toString(),
          deadline:
              DateTime.tryParse((j['deadline'] ?? '').toString()) ??
              DateTime.now(),
          supportsStatusTracking:
              (j['supports_status_tracking'] ?? false) == true,
          applicationStatus: OpportunityApplicationStatus.fromWire(
            j['application_status'] as String?,
          ),
        );
      },
      previewAdapter: () {
        final idx = _demo.opportunities.indexWhere((o) => o.id == opportunityId);
        if (idx == -1) return null;
        final current = _demo.opportunities[idx];
        if (current.applicationStatus ==
            OpportunityApplicationStatus.notStarted) {
          _demo.opportunities[idx] = current.copyWith(
            applicationStatus: OpportunityApplicationStatus.externalLinkOpened,
            lastStatusSyncedAt: DateTime.now(),
          );
        }
        return _demo.opportunities[idx];
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 10. NOTIFICATIONS
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<AppNotificationItem>>> fetchNotifications() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.notifications}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.notifications,
        );
        return _extractList(response.data)
            .map(
              (j) => AppNotificationItem(
                id: (j['id'] ?? '').toString(),
                title: (j['title'] ?? '').toString(),
                body: (j['body'] ?? '').toString(),
                category: (j['category'] ?? 'general').toString(),
                createdAt:
                    DateTime.tryParse((j['created_at'] ?? '').toString()) ??
                    DateTime.now(),
                isRead: (j['is_read'] ?? false) == true,
                deepLinkRoute:
                    (j['deep_link_route'] ?? '/dashboard/beneficiary')
                        .toString(),
              ),
            )
            .toList(growable: false);
      },
      previewAdapter: () =>
          List<AppNotificationItem>.unmodifiable(_demo.notifications),
    );
  }

  Future<ApiResult<void>> markNotificationRead(String id) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'PATCH ${FeatureApiEndpoints.markNotificationRead(id)}',
      remoteCall: () async {
        await dio.patch<void>(FeatureApiEndpoints.markNotificationRead(id));
      },
      previewAdapter: () {
        final idx = _demo.notifications.indexWhere((n) => n.id == id);
        if (idx != -1) {
          _demo.notifications[idx] = _demo.notifications[idx].copyWith(
            isRead: true,
          );
        }
      },
    );
  }

  Future<ApiResult<void>> markAllNotificationsRead() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.markAllNotificationsRead}',
      remoteCall: () async {
        await dio.post<void>(FeatureApiEndpoints.markAllNotificationsRead);
      },
      previewAdapter: () {
        for (var i = 0; i < _demo.notifications.length; i++) {
          _demo.notifications[i] = _demo.notifications[i].copyWith(
            isRead: true,
          );
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 11. AID HISTORY
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<AidDistributionRecord>>> fetchAidHistory() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.beneficiaryAidHistory}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.beneficiaryAidHistory,
        );
        return _extractList(
          response.data,
        ).map(AidDistributionRecord.fromJson).toList(growable: false);
      },
      previewAdapter: () =>
          List<AidDistributionRecord>.unmodifiable(_demo.aidHistory),
    );
  }

  // ---------------------------------------------------------------------------
  // 12. QR FEATURES
  // ---------------------------------------------------------------------------

  Future<ApiResult<BeneficiaryQrToken>> fetchBeneficiaryQrToken({
    bool forceRefresh = false,
  }) {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.beneficiaryQrToken}',
      remoteCall: () async {
        final response = await dio.get<Map<String, dynamic>>(
          FeatureApiEndpoints.beneficiaryQrToken,
          queryParameters: {'refresh': forceRefresh},
        );
        final j = response.data ?? const {};
        return BeneficiaryQrToken(
          beneficiaryRef: (j['beneficiary_ref'] ?? '').toString(),
          beneficiaryName: (j['beneficiary_name'] ?? '').toString(),
          shelterName: (j['shelter_name'] ?? '').toString(),
          token: (j['token'] ?? '').toString(),
          issuedAt:
              DateTime.tryParse((j['issued_at'] ?? '').toString()) ??
              DateTime.now(),
          expiresAt:
              DateTime.tryParse((j['expires_at'] ?? '').toString()) ??
              DateTime.now().add(const Duration(minutes: 15)),
        );
      },
      previewAdapter: () {
        if (forceRefresh || _demo.activeQrToken.isExpired) {
          final now = DateTime.now();
          _demo.activeQrToken = BeneficiaryQrToken(
            beneficiaryRef: _demo.beneficiaryProfile.referenceNumber,
            beneficiaryName: _demo.beneficiaryProfile.fullName,
            shelterName: _demo.beneficiaryProfile.shelterName,
            token:
                'ABQR:V1:${_demo.beneficiaryProfile.referenceNumber}:VALID:${now.millisecondsSinceEpoch}',
            issuedAt: now,
            expiresAt: now.add(const Duration(minutes: 15)),
          );
        }
        return _demo.activeQrToken;
      },
    );
  }

  Future<ApiResult<QrVerificationResult>> verifyQrToken(String rawToken) {
    final trimmed = rawToken.trim();
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'POST ${FeatureApiEndpoints.verifyQrToken}',
      remoteCall: () async {
        final response = await dio.post<Map<String, dynamic>>(
          FeatureApiEndpoints.verifyQrToken,
          data: {'token': trimmed},
        );
        final j = response.data ?? const {};
        return QrVerificationResult(
          status: QrVerificationStatus.fromWire(j['status'] as String?),
          message: (j['message'] ?? '').toString(),
          beneficiaryRef: j['beneficiary_ref'] as String?,
          beneficiaryName: j['beneficiary_name'] as String?,
          shelterName: j['shelter_name'] as String?,
          householdSize: (j['household_size'] as num?)?.toInt(),
          verifiedAt: j['verified_at'] is String
              ? DateTime.tryParse(j['verified_at'] as String)
              : DateTime.now(),
          expiredAt: j['expired_at'] is String
              ? DateTime.tryParse(j['expired_at'] as String)
              : null,
        );
      },
      previewAdapter: () {
        if (trimmed.isEmpty || !trimmed.startsWith('ABQR:V1:')) {
          return const QrVerificationResult(
            status: QrVerificationStatus.invalid,
            message:
                'Unrecognized or malformed QR token signature. Please ask the beneficiary to refresh their code.',
          );
        }
        final parts = trimmed.split(':');
        if (trimmed.contains(':EXPIRED')) {
          return QrVerificationResult(
            status: QrVerificationStatus.expired,
            message:
                'This beneficiary QR token has expired. Ask the beneficiary to generate a fresh QR token.',
            beneficiaryRef: parts.length > 2 ? parts[2] : null,
            expiredAt: DateTime.now().subtract(const Duration(minutes: 20)),
          );
        }
        if (trimmed.contains(':REVOKED')) {
          return QrVerificationResult(
            status: QrVerificationStatus.revoked,
            message:
                'This QR token has been revoked and cannot be used for aid distribution.',
            beneficiaryRef: parts.length > 2 ? parts[2] : null,
          );
        }
        final ref = parts.length > 2
            ? parts[2]
            : _demo.beneficiaryProfile.referenceNumber;
        return QrVerificationResult(
          status: QrVerificationStatus.valid,
          message: 'Beneficiary identity and shelter registration verified.',
          beneficiaryRef: ref,
          beneficiaryName: _demo.beneficiaryProfile.fullName,
          shelterName: _demo.beneficiaryProfile.shelterName,
          householdSize: _demo.beneficiaryProfile.householdSize,
          verifiedAt: DateTime.now(),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 13. MAP (SHELTERS & AUTHORIZED SERVICE LOCATIONS ONLY — ZERO BENEFICIARY GPS)
  // ---------------------------------------------------------------------------

  Future<ApiResult<List<AuthorizedMapLocation>>> fetchAuthorizedMapLocations() {
    return _withBackendOrPreviewAdapter(
      endpointLabel: 'GET ${FeatureApiEndpoints.mapLocations}',
      remoteCall: () async {
        final response = await dio.get<dynamic>(
          FeatureApiEndpoints.mapLocations,
        );
        return _extractList(response.data)
            .where((j) => (j['is_authorized_facility'] ?? true) == true)
            .map(
              (j) => AuthorizedMapLocation(
                id: (j['id'] ?? '').toString(),
                name: (j['name'] ?? '').toString(),
                type: MapLocationType.fromWire(j['type'] as String?),
                latitude: (j['latitude'] as num?)?.toDouble() ?? 31.9,
                longitude: (j['longitude'] as num?)?.toDouble() ?? 35.2,
                districtLabel: (j['district_label'] ?? '').toString(),
                operatingHours: (j['operating_hours'] ?? '').toString(),
                servicesOffered: ((j['services_offered'] as List?) ?? const [])
                    .map((e) => e.toString())
                    .toList(growable: false),
                isAuthorizedFacility: true,
                contactPhone: j['contact_phone'] as String?,
                capacityNote: j['capacity_note'] as String?,
                accessibilityNote: j['accessibility_note'] as String?,
              ),
            )
            .toList(growable: false);
      },
      previewAdapter: () => List<AuthorizedMapLocation>.unmodifiable(
        _demo.mapLocations.where((l) => l.isAuthorizedFacility),
      ),
    );
  }

  List<Map<String, dynamic>> _extractList(dynamic data) {
    if (data is List) {
      return data.whereType<Map<String, dynamic>>().toList(growable: false);
    }
    if (data is Map<String, dynamic>) {
      final inner = data['data'] ?? data['items'] ?? data['results'];
      if (inner is List) {
        return inner.whereType<Map<String, dynamic>>().toList(growable: false);
      }
    }
    return const [];
  }
}

final demoFallbackStoreProvider = Provider<DemoFallbackStore>((ref) {
  return DemoFallbackStore();
});

/// Feature repository consuming Core's shared [dioClientProvider] & [appConfigProvider].
final accessBridgeRepositoryProvider = Provider<AccessBridgeRepository>((ref) {
  return AccessBridgeRepository(
    dio: ref.watch(dioClientProvider).dio,
    config: ref.watch(appConfigProvider),
    allowPreviewFallback: ref.watch(allowIntegrationAdapterFallbackProvider),
    demoStore: ref.watch(demoFallbackStoreProvider),
  );
});
