import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../models/coverage_analytics.dart';

/// Repository loading humanitarian coverage analytics with SQLite cache fallback.
class CoverageAnalyticsRepository {
  CoverageAnalyticsRepository({
    required this._apiClient,
    required this._offlineStore,
    required this._connectivity,
  });

  static const String cacheKey = 'coverage_analytics_report_v1';

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final ConnectivityMonitor _connectivity;

  Future<CoverageAnalyticsReport> fetchReport() async {
    final online = await _connectivity.isOnline();
    if (!online) {
      return _readCachedOrThrow(
        'Offline and no cached coverage analytics snapshot is available yet.',
      );
    }

    try {
      final response = await _apiClient.get(SmartEndpoints.coverageAnalytics);
      final map = response.requireJsonMap();
      final report = CoverageAnalyticsReport.fromBackendJson(map);
      await _offlineStore.writeJsonCache(cacheKey, report.toJson());
      return report;
    } on SmartNetworkException {
      return _readCachedOrThrow(
        'Unable to reach analytics endpoint and no cached snapshot exists.',
      );
    }
  }

  Future<CoverageAnalyticsReport> _readCachedOrThrow(String fallbackError) async {
    final cached = await _offlineStore.readJsonCache(cacheKey);
    if (cached == null) {
      throw SmartNetworkException(message: fallbackError);
    }
    return CoverageAnalyticsReport.fromBackendJson(cached, isFromCache: true);
  }
}
