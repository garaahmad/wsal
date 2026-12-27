import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/json_parsing.dart';
import '../../offline/storage/offline_store.dart';
import '../../offline/sync/connectivity_monitor.dart';
import '../models/operational_location.dart';

/// Repository loading authorized public/operational humanitarian map locations.
///
/// Actively filters out any private or unauthorized coordinate payload both on
/// fetch and when reading from SQLite cache.
class OperationalMapRepository {
  OperationalMapRepository({
    required this._apiClient,
    required this._offlineStore,
    required this._connectivity,
  });

  static const String cacheKey = 'operational_locations_v1';

  final SmartApiClient _apiClient;
  final OfflineStore _offlineStore;
  final ConnectivityMonitor _connectivity;

  Future<List<OperationalLocation>> fetchAuthorizedLocations() async {
    final online = await _connectivity.isOnline();
    if (!online) {
      return _readCachedLocations();
    }

    try {
      final response = await _apiClient.get(
        SmartEndpoints.operationalLocations,
        queryParameters: const <String, dynamic>{
          'scope': 'authorized_operational',
        },
      );
      final rawList = response.requireJsonList(listKey: 'locations');
      final authorized = _filterAuthorized(rawList);
      await _offlineStore.writeJsonCache(cacheKey, <String, dynamic>{
        'locations': authorized.map((l) => l.toJson()).toList(growable: false),
      });
      return authorized;
    } on SmartNetworkException {
      return _readCachedLocations();
    }
  }

  Future<List<OperationalLocation>> _readCachedLocations() async {
    final cached = await _offlineStore.readJsonCache(cacheKey);
    if (cached == null) return const <OperationalLocation>[];
    final raw = cached['locations'];
    if (raw is! List) return const <OperationalLocation>[];
    return _filterAuthorized(raw);
  }

  List<OperationalLocation> _filterAuthorized(List<dynamic> rawItems) {
    final result = <OperationalLocation>[];
    for (final raw in rawItems) {
      final map = SmartJson.asMap(raw, context: 'operational_location');
      final parsed = OperationalLocation.tryParseAuthorizedPublic(map);
      if (parsed != null) {
        result.add(parsed);
      }
    }
    return result;
  }
}
