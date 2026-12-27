import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class ControllableConnectivity implements ConnectivityMonitor {
  ControllableConnectivity({this.online = false});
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
  late ControllableConnectivity connectivity;
  late OfflineSyncEngine engine;

  setUp(() {
    db = AccessBridgeOfflineDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customDatabasePath: inMemoryDatabasePath,
    );
    store = OfflineStore(database: db);
    apiClient = MockSmartApiClient();
    connectivity = ControllableConnectivity(online: false);
    engine = OfflineSyncEngine(
      store: store,
      apiClient: apiClient,
      connectivity: connectivity,
    );
  });

  tearDown(() async {
    await engine.dispose();
    await db.close();
  });

  testWidgets(
    'OfflineFormsScreen saves beneficiary locally while offline and SyncQueueScreen resolves 409 conflict explicitly',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            offlineStoreProvider.overrideWithValue(store),
            offlineSyncEngineProvider.overrideWithValue(engine),
          ],
          child: const MaterialApp(home: OfflineFormsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('offline_beneficiary_name')),
        'Yousef Al-Masri',
      );
      await tester.enterText(
        find.byKey(const Key('offline_beneficiary_shelter_code')),
        'SH-KHAN-07',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_offline_beneficiary_button')),
      );
      await tester.tap(find.byKey(const Key('save_offline_beneficiary_button')));
      await tester.pumpAndSettle();

      final stored = await store.getOfflineRecords();
      expect(stored, hasLength(1));
      expect(stored.single.payload['full_name'], 'Yousef Al-Masri');

      // Go online and simulate a 409 conflict on sync
      connectivity.online = true;
      when(
        () => apiClient.post(
          SmartEndpoints.beneficiaries,
          body: any(named: 'body'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenThrow(
        const SmartConflictException(
          message: 'Server record modified concurrently.',
          serverVersion: 'v3',
          serverSnapshot: <String, dynamic>{
            'full_name': 'Yousef Al-Masri',
            'shelter_code': 'SH-KHAN-08',
            'version': 'v3',
          },
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            offlineStoreProvider.overrideWithValue(store),
            offlineSyncEngineProvider.overrideWithValue(engine),
          ],
          child: const MaterialApp(home: SyncQueueScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sync_now_button')));
      await tester.pumpAndSettle();

      expect(find.text('Resolve Conflict'), findsOneWidget);
      await tester.tap(find.text('Resolve Conflict'));
      await tester.pumpAndSettle();

      expect(find.text('Sync Conflict Detected'), findsOneWidget);
      expect(find.text('Accept Server'), findsOneWidget);

      await tester.tap(find.text('Accept Server'));
      await tester.pumpAndSettle();

      final resolvedRecord = await store.getOfflineRecordById(
        stored.single.localId,
      );
      expect(resolvedRecord?.syncStatus, LocalSyncStatus.synced);
      expect(resolvedRecord?.payload['shelter_code'], 'SH-KHAN-08');
      expect(
        (resolvedRecord?.payload['preserved_local_submission']
            as Map<String, dynamic>)['shelter_code'],
        'SH-KHAN-07',
      );
    },
  );
}
