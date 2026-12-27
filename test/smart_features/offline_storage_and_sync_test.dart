import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({bool initialOnline = true})
    : _online = initialOnline;

  bool _online;
  final _controller = StreamController<bool>.broadcast();

  void setOnline(bool online) {
    _online = online;
    _controller.add(online);
  }

  @override
  Future<bool> isOnline() async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}

void main() {
  sqfliteFfiInit();

  late AccessBridgeOfflineDatabase db;
  late OfflineStore store;
  late MockSmartApiClient apiClient;
  late FakeConnectivityMonitor connectivity;
  late OfflineSyncEngine engine;
  late DateTime currentTime;

  setUp(() async {
    currentTime = DateTime.utc(2026, 12, 27, 12, 0, 0);
    db = AccessBridgeOfflineDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customDatabasePath: inMemoryDatabasePath,
    );
    store = OfflineStore(database: db, clock: () => currentTime);
    apiClient = MockSmartApiClient();
    connectivity = FakeConnectivityMonitor(initialOnline: true);
    engine = OfflineSyncEngine(
      store: store,
      apiClient: apiClient,
      connectivity: connectivity,
      clock: () => currentTime,
      baseBackoff: const Duration(seconds: 10),
    );
  });

  tearDown(() async {
    await engine.dispose();
    await connectivity.dispose();
    await db.close();
  });

  group('Offline operations & SQLite persistence', () {
    test(
      'saves beneficiary, need, and service request locally and preserves data while offline',
      () async {
        connectivity.setOnline(false);

        final beneficiary = await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'أحمد العبدالله',
            familySize: 6,
            shelterCode: 'SH-NORTH-01',
            nationalIdLast4: '4821',
          ),
        );
        final need = await store.saveOfflineNeed(
          OfflineNeedInput(
            beneficiaryReference: beneficiary.localId,
            category: 'water',
            description: 'Clean drinking water jerrycans',
            quantity: 4,
            urgency: 'critical',
          ),
        );
        final service = await store.saveOfflineServiceRequest(
          OfflineServiceRequestInput(
            beneficiaryReference: beneficiary.localId,
            serviceType: 'medical_referral',
            details: 'Pediatric clinic checkup',
            preferredLocationCode: 'SP-CENTRAL-02',
          ),
        );

        final records = await store.getOfflineRecords();
        final queue = await store.getSyncQueueItems();

        expect(records, hasLength(3));
        expect(queue, hasLength(3));
        expect(
          records.map((r) => r.localId),
          containsAll(<String>[beneficiary.localId, need.localId, service.localId]),
        );

        final summary = await engine.synchronize();
        expect(summary.skippedOffline, isTrue);
        expect(summary.processedCount, 0);
        verifyNever(
          () => apiClient.post(
            any(),
            body: any(named: 'body'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        );

        // Local records remain intact in SQLite after skipped offline sync
        final stillPersisted = await store.getOfflineRecords(
          status: LocalSyncStatus.pending,
        );
        expect(stillPersisted, hasLength(3));
      },
    );

    test(
      'prevents duplicate local submissions when the same idempotency key is reused',
      () async {
        const key = 'idem-beneficiary-001';
        final first = await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'Fatima Hassan',
            familySize: 5,
            shelterCode: 'SH-SOUTH-03',
          ),
          idempotencyKey: key,
        );
        final duplicate = await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'Fatima Hassan',
            familySize: 5,
            shelterCode: 'SH-SOUTH-03',
          ),
          idempotencyKey: key,
        );

        expect(duplicate.localId, equals(first.localId));
        final queue = await store.getSyncQueueItems();
        expect(queue, hasLength(1));
        expect(queue.single.idempotencyKey, equals(key));
      },
    );
  });

  group('Synchronization engine, duplicate prevention & retry backoff', () {
    test(
      'syncs pending queue with idempotency keys and blocks overlapping sync calls',
      () async {
        await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'Sami Khalil',
            familySize: 3,
            shelterCode: 'SH-GAZA-09',
          ),
          idempotencyKey: 'idem-sync-001',
        );

        final responseCompleter = Completer<SmartApiResponse>();
        when(
          () => apiClient.post(
            SmartEndpoints.beneficiaries,
            body: any(named: 'body'),
            idempotencyKey: 'idem-sync-001',
          ),
        ).thenAnswer((_) => responseCompleter.future);

        final firstRun = engine.synchronize();
        final overlappingRun = await engine.synchronize();
        expect(overlappingRun.processedCount, 0);

        responseCompleter.complete(
          const SmartApiResponse(
            statusCode: 201,
            data: <String, dynamic>{
              'id': 'srv-ben-77',
              'version': 'v1',
            },
          ),
        );

        final result = await firstRun;
        expect(result.syncedCount, 1);
        expect(result.failedCount, 0);
        verify(
          () => apiClient.post(
            SmartEndpoints.beneficiaries,
            body: any(named: 'body'),
            idempotencyKey: 'idem-sync-001',
          ),
        ).called(1);

        final records = await store.getOfflineRecords();
        expect(records.single.syncStatus, LocalSyncStatus.synced);
        expect(records.single.serverId, 'srv-ben-77');
      },
    );

    test(
      'retries failed operations after transient failure while preserving local payload',
      () async {
        final saved = await store.saveOfflineNeed(
          const OfflineNeedInput(
            beneficiaryReference: 'BEN-102',
            category: 'medical',
            description: 'Insulin pens',
            quantity: 2,
            urgency: 'critical',
          ),
          idempotencyKey: 'idem-need-retry',
        );

        var attempts = 0;
        when(
          () => apiClient.post(
            SmartEndpoints.needs,
            body: any(named: 'body'),
            idempotencyKey: 'idem-need-retry',
          ),
        ).thenAnswer((_) async {
          attempts++;
          if (attempts == 1) {
            throw const SmartNetworkException(
              message: 'Temporary timeout',
              isTimeout: true,
            );
          }
          return const SmartApiResponse(
            statusCode: 201,
            data: <String, dynamic>{'id': 'srv-need-9'},
          );
        });

        final failedRun = await engine.synchronize();
        expect(failedRun.failedCount, 1);
        expect(failedRun.syncedCount, 0);

        // Before backoff expires, automatic sync does not hammer the server.
        final throttledRun = await engine.synchronize();
        expect(throttledRun.processedCount, 0);

        // Manual retry succeeds using the exact same idempotency key.
        final queueItems = await store.getSyncQueueItems();
        final retried = await engine.retryItem(queueItems.single.id);
        expect(retried.syncedCount, 1);

        final updated = await store.getOfflineRecordById(saved.localId);
        expect(updated?.syncStatus, LocalSyncStatus.synced);
        expect(updated?.payload['description'], 'Insulin pens');
      },
    );

    test(
      'detects HTTP 409 conflicts without silently overwriting server data and supports explicit resolution',
      () async {
        final saved = await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'Layla Mansour',
            familySize: 7,
            shelterCode: 'SH-02',
            baseVersion: 'v1',
          ),
          idempotencyKey: 'idem-conflict-1',
        );

        when(
          () => apiClient.post(
            SmartEndpoints.beneficiaries,
            body: any(named: 'body'),
            idempotencyKey: 'idem-conflict-1',
          ),
        ).thenThrow(
          const SmartConflictException(
            message: 'Beneficiary record was updated on the server (v2).',
            serverVersion: 'v2',
            serverSnapshot: <String, dynamic>{
              'full_name': 'Layla Mansour',
              'family_size': 6,
              'shelter_code': 'SH-04',
              'version': 'v2',
            },
          ),
        );

        final run = await engine.synchronize();
        expect(run.conflictCount, 1);

        final conflictedRecord = await store.getOfflineRecordById(saved.localId);
        expect(conflictedRecord?.syncStatus, LocalSyncStatus.conflict);
        expect(conflictedRecord?.conflictServerSnapshot?['shelter_code'], 'SH-04');
        expect(conflictedRecord?.payload['family_size'], 7);

        // Option A: Re-queue reviewed copy mints a brand-new idempotency key & keeps review flag
        final queueItem = (await store.getSyncQueueItems()).single;
        await engine.resolveConflict(
          queueItemId: queueItem.id,
          choice: ConflictResolutionChoice.resubmitWithReviewedChanges,
          reviewedPayload: <String, dynamic>{
            'full_name': 'Layla Mansour',
            'family_size': 7,
            'shelter_code': 'SH-04',
          },
          baseServerVersion: 'v2',
        );

        final updatedQueue = (await store.getSyncQueueItems()).single;
        expect(updatedQueue.status, SyncQueueStatus.pending);
        expect(updatedQueue.idempotencyKey, isNot('idem-conflict-1'));
        expect(updatedQueue.payload['base_version'], 'v2');
        expect(updatedQueue.payload['conflict_reviewed_by_user'], isTrue);
      },
    );

    test(
      'persists backend duplicate warnings returned during sync without auto-merging',
      () async {
        final saved = await store.saveOfflineBeneficiary(
          const OfflineBeneficiaryInput(
            fullName: 'Omar Nasser',
            familySize: 5,
            shelterCode: 'SH-11',
          ),
          idempotencyKey: 'idem-dup-sync',
        );

        when(
          () => apiClient.post(
            SmartEndpoints.beneficiaries,
            body: any(named: 'body'),
            idempotencyKey: 'idem-dup-sync',
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 201,
            data: <String, dynamic>{
              'id': 'srv-ben-500',
              'duplicate_warnings': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'warn-100',
                  'warning_type': 'duplicate_beneficiary',
                  'confidence': 0.91,
                  'summary': 'Possible duplicate household match.',
                  'matching_records': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'record_id': 'ben-44',
                      'display_name': 'Omar N.',
                      'matched_fields': <String>['full_name', 'shelter_code'],
                      'match_score': 0.91,
                    },
                  ],
                },
              ],
            },
          ),
        );

        final summary = await engine.synchronize();
        expect(summary.syncedCount, 1);
        expect(summary.duplicateWarnings, hasLength(1));
        expect(summary.duplicateWarnings.single.autoMergeAllowed, isFalse);

        final record = await store.getOfflineRecordById(saved.localId);
        expect(record?.syncStatus, LocalSyncStatus.duplicateFlagged);

        final storedWarnings = await store.getDuplicateWarnings();
        expect(storedWarnings, hasLength(1));
        expect(storedWarnings.single.reviewStatus, DuplicateReviewStatus.pendingReview);
      },
    );
  });
}
