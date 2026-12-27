import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/data/access_bridge_repository.dart';
import '../../shared/models/feature_models.dart';

final beneficiaryDashboardProvider =
    FutureProvider<ApiResult<BeneficiaryDashboardData>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchBeneficiaryDashboard();
    });

final sheltersProvider = FutureProvider<ApiResult<List<ShelterInfo>>>((ref) {
  return ref.watch(accessBridgeRepositoryProvider).fetchShelters();
});

final needsListProvider = FutureProvider<ApiResult<List<NeedItem>>>((ref) {
  return ref.watch(accessBridgeRepositoryProvider).fetchNeeds();
});

final needDetailProvider =
    FutureProvider.family<ApiResult<NeedItem?>, String>((ref, id) {
      return ref.watch(accessBridgeRepositoryProvider).fetchNeedById(id);
    });

final serviceRequestsProvider =
    FutureProvider<ApiResult<List<ServiceRequestItem>>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchServiceRequests();
    });

final serviceRequestDetailProvider =
    FutureProvider.family<ApiResult<ServiceRequestItem?>, String>((ref, id) {
      return ref
          .watch(accessBridgeRepositoryProvider)
          .fetchServiceRequestById(id);
    });

final aidHistoryProvider =
    FutureProvider<ApiResult<List<AidDistributionRecord>>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchAidHistory();
    });

final organizationDashboardProvider =
    FutureProvider<ApiResult<OrganizationDashboardData>>((ref) {
      return ref
          .watch(accessBridgeRepositoryProvider)
          .fetchOrganizationDashboard();
    });

final shelterManagerDashboardProvider =
    FutureProvider<ApiResult<ShelterManagerDashboardData>>((ref) {
      return ref
          .watch(accessBridgeRepositoryProvider)
          .fetchShelterManagerDashboard();
    });

final superAdminDashboardProvider =
    FutureProvider<ApiResult<SuperAdminDashboardData>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchSuperAdminDashboard();
    });

final opportunitiesProvider = FutureProvider<ApiResult<List<OpportunityItem>>>(
  (ref) {
    return ref.watch(accessBridgeRepositoryProvider).fetchOpportunities();
  },
);

final notificationsProvider =
    FutureProvider<ApiResult<List<AppNotificationItem>>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchNotifications();
    });

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final asyncItems = ref.watch(notificationsProvider);
  return asyncItems.maybeWhen(
    data: (res) => res.data.where((n) => !n.isRead).length,
    orElse: () => 0,
  );
});

final beneficiaryQrTokenProvider =
    FutureProvider<ApiResult<BeneficiaryQrToken>>((ref) {
      return ref.watch(accessBridgeRepositoryProvider).fetchBeneficiaryQrToken();
    });

final mapLocationsProvider =
    FutureProvider<ApiResult<List<AuthorizedMapLocation>>>((ref) {
      return ref
          .watch(accessBridgeRepositoryProvider)
          .fetchAuthorizedMapLocations();
    });
