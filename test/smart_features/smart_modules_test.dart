import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class ToggleConnectivity implements ConnectivityMonitor {
  ToggleConnectivity({this.online = true});
  bool online;

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onConnectivityChanged => Stream<bool>.value(online);
}

void main() {
  sqfliteFfiInit();

  late AccessBridgeOfflineDatabase db;
  late OfflineStore store;
  late MockSmartApiClient apiClient;
  late ToggleConnectivity connectivity;

  setUp(() {
    db = AccessBridgeOfflineDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customDatabasePath: inMemoryDatabasePath,
    );
    store = OfflineStore(database: db);
    apiClient = MockSmartApiClient();
    connectivity = ToggleConnectivity(online: true);
  });

  tearDown(() async {
    await db.close();
  });

  group('DuplicateDetectionRepository (no auto-merge)', () {
    test('submits human review status with auto_merge=false and queues when offline', () async {
      final repo = DuplicateDetectionRepository(
        apiClient: apiClient,
        offlineStore: store,
        connectivity: connectivity,
      );

      final warning = DuplicateWarning.fromJson(const <String, dynamic>{
        'id': 'dup-77',
        'warning_type': 'repeated_aid',
        'confidence': 0.94,
        'summary': 'Same family received food parcel 2 days ago.',
        'matching_records': <Map<String, dynamic>>[
          <String, dynamic>{
            'record_id': 'aid-501',
            'display_name': 'Al-Najar Family',
            'aid_type': 'Food Parcel',
            'matched_fields': <String>['family_id', 'aid_type'],
            'match_score': 0.94,
          },
        ],
      });
      await store.upsertDuplicateWarnings(<DuplicateWarning>[warning]);

      connectivity.online = false;
      final updated = await repo.submitReviewDecision(
        warning: warning,
        newStatus: DuplicateReviewStatus.flaggedDuplicate,
        notes: 'Hold until field coordinator confirms',
      );

      expect(updated.reviewStatus, DuplicateReviewStatus.flaggedDuplicate);
      expect(updated.autoMergeAllowed, isFalse);

      final queued = await store.getSyncQueueItems();
      expect(queued, hasLength(1));
      expect(queued.single.payload['auto_merge'], isFalse);
      expect(queued.single.payload['review_status'], 'flagged_duplicate');
    });
  });

  group('SmartNotificationsRepository & Screen', () {
    testWidgets(
      'displays notifications, marks read on tap, triggers navigation, and keeps push disabled without credentials',
      (tester) async {
        final repo = SmartNotificationsRepository(
          apiClient: apiClient,
          offlineStore: store,
          connectivity: connectivity,
          pushBridge: const DisabledPushNotificationBridge(),
        );

        expect(await repo.registerPushDeviceIfConfigured(), isFalse);

        when(() => apiClient.get(SmartEndpoints.notifications)).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'notifications': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'notif-1',
                  'title': 'Possible Duplicate Review Needed',
                  'body': 'A new repeated-aid warning awaits manual verification.',
                  'category': 'duplicate_alert',
                  'is_read': false,
                  'route_target': '/smart/duplicates',
                  'created_at': '2026-12-27T11:00:00Z',
                },
              ],
            },
          ),
        );
        when(
          () => apiClient.patch(
            SmartEndpoints.notificationRead('notif-1'),
            body: any(named: 'body'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(statusCode: 200, data: <String, dynamic>{}),
        );

        String? navigatedTo;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              smartNotificationsRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              home: SmartNotificationsScreen(
                onNavigateToRoute: (route) => navigatedTo = route,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Notifications (1)'), findsOneWidget);
        expect(find.text('Possible Duplicate Review Needed'), findsOneWidget);

        await tester.tap(find.byKey(const Key('notification_tile_notif-1')));
        await tester.pumpAndSettle();

        expect(navigatedTo, '/smart/duplicates');
        expect(find.text('Notifications'), findsOneWidget);
      },
    );
  });

  group('CoverageAnalytics — delivered vs planned aid separation', () {
    testWidgets(
      'renders registered families, covered/uncovered needs, data quality, and separates Delivered vs Planned aid',
      (tester) async {
        final repo = CoverageAnalyticsRepository(
          apiClient: apiClient,
          offlineStore: store,
          connectivity: connectivity,
        );

        when(() => apiClient.get(SmartEndpoints.coverageAnalytics)).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'registered_families': 1240,
              'covered_needs': 810,
              'uncovered_needs': 430,
              'actual_delivered_aid_total': 620,
              'planned_aid_total': 950,
              'potential_duplicate_beneficiaries': 19,
              'potential_repeated_aid': 7,
              'aid_by_sector': <Map<String, dynamic>>[
                <String, dynamic>{
                  'sector': 'Food',
                  'delivered_units': 300,
                  'planned_units': 450,
                },
                <String, dynamic>{
                  'sector': 'Water',
                  'delivered_units': 200,
                  'planned_units': 300,
                },
                <String, dynamic>{
                  'sector': 'Medical',
                  'delivered_units': 120,
                  'planned_units': 200,
                },
              ],
              'data_quality': <String, dynamic>{
                'completeness_rate': 0.92,
                'verified_records': 1140,
                'records_with_missing_fields': 100,
                'pending_ocr_reviews': 14,
              },
            },
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              coverageAnalyticsRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(home: CoverageAnalyticsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1240'), findsOneWidget);
        expect(find.text('Actual Delivered Aid: 620'), findsOneWidget);
        expect(find.text('Planned Aid (Undelivered): 950'), findsOneWidget);
        expect(find.text('92%'), findsOneWidget);

        // Verify offline SQLite cache fallback works when disconnected
        connectivity.online = false;
        final cachedReport = await repo.fetchReport();
        expect(cachedReport.isFromCache, isTrue);
        expect(cachedReport.actualDeliveredAidTotal, 620);
        expect(cachedReport.plannedAidTotal, 950);
      },
    );
  });

  group('OperationalMap — strict public/operational location filter', () {
    testWidgets(
      'filters out private beneficiary addresses and renders authorized operational locations',
      (tester) async {
        final repo = OperationalMapRepository(
          apiClient: apiClient,
          offlineStore: store,
          connectivity: connectivity,
        );

        when(
          () => apiClient.get(
            SmartEndpoints.operationalLocations,
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'locations': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'loc-shelter-1',
                  'name': 'Al-Amal Public Shelter',
                  'type': 'shelter',
                  'latitude': 31.502,
                  'longitude': 34.467,
                  'availability': 'open',
                  'visibility': 'public',
                  'services_offered': <String>['Water', 'Primary Care'],
                },
                // Private residence MUST be rejected!
                <String, dynamic>{
                  'id': 'loc-private-99',
                  'name': 'Private Beneficiary Home',
                  'type': 'shelter',
                  'latitude': 31.510,
                  'longitude': 34.470,
                  'availability': 'open',
                  'visibility': 'private',
                  'is_private_residence': true,
                },
                <String, dynamic>{
                  'id': 'loc-org-2',
                  'name': 'Humanitarian Relief Hub',
                  'type': 'humanitarian_organization',
                  'latitude': 31.505,
                  'longitude': 34.462,
                  'availability': 'limited',
                  'visibility': 'operational',
                  'services_offered': <String>['Coordination', 'Referrals'],
                },
              ],
            },
          ),
        );

        final authorized = await repo.fetchAuthorizedLocations();
        expect(authorized, hasLength(2));
        expect(
          authorized.any((loc) => loc.id == 'loc-private-99'),
          isFalse,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              operationalMapRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              home: OperationalMapScreen(enableNetworkTiles: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Al-Amal Public Shelter'), findsOneWidget);
        expect(find.text('Private Beneficiary Home'), findsNothing);
      },
    );
  });
}
