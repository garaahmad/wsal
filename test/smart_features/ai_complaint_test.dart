import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class TestConnectivity implements ConnectivityMonitor {
  TestConnectivity({this.online = true});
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
  late TestConnectivity connectivity;
  late AiComplaintRepository repository;

  setUp(() {
    db = AccessBridgeOfflineDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customDatabasePath: inMemoryDatabasePath,
    );
    store = OfflineStore(database: db);
    apiClient = MockSmartApiClient();
    connectivity = TestConnectivity(online: true);
    repository = AiComplaintRepository(
      apiClient: apiClient,
      offlineStore: store,
      connectivity: connectivity,
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('AiComplaintRepository', () {
    test(
      'formats Palestinian Arabic complaint via backend AI endpoint without determining eligibility',
      () async {
        const arabicInput =
            'احنا عيلة نازحة في مركز إيواء خانيونس وما وصلنا مياه شرب من أربع أيام.';

        when(
          () => apiClient.post(
            SmartEndpoints.aiFormatComplaint,
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'draft': <String, dynamic>{
                'title': 'انقطاع مياه الشرب في مركز إيواء خانيونس',
                'category': 'Water & Sanitation (WASH)',
                'description':
                    'أسرة نازحة في مركز إيواء خانيونس تبلغ عن انقطاع مياه الشرب لمدة أربعة أيام.',
                'suggested_urgency': 'critical',
                'suggested_responsible_organization': 'WASH Cluster / Municipal Water Unit',
                'requested_action': 'توفير مياه شرب عاجلة لمركز الإيواء.',
                'language': 'ar-PS',
              },
            },
          ),
        );

        final draft = await repository.formatComplaint(
          rawDescription: arabicInput,
        );

        expect(draft.languageCode, 'ar-PS');
        expect(draft.suggestedUrgency, ComplaintUrgency.critical);
        expect(draft.isUserApproved, isFalse);
        expect(draft.determinesHumanitarianEligibility, isFalse);
        expect(
          draft.suggestedResponsibleOrganization,
          'WASH Cluster / Municipal Water Unit',
        );

        // Must reject unapproved submission
        await expectLater(
          repository.submitApprovedComplaint(draft),
          throwsA(isA<SmartValidationException>()),
        );
      },
    );

    test(
      'handles AI service failures (503) and malformed/invalid backend responses cleanly',
      () async {
        when(
          () => apiClient.post(
            SmartEndpoints.aiFormatComplaint,
            body: any(named: 'body'),
          ),
        ).thenThrow(
          const SmartServiceUnavailableException(
            message: 'Backend AI service temporarily overloaded.',
            statusCode: 503,
          ),
        );

        await expectLater(
          repository.formatComplaint(
            rawDescription: 'We need urgent medical support at Shelter B.',
          ),
          throwsA(isA<SmartServiceUnavailableException>()),
        );

        // Invalid response missing required structured fields
        when(
          () => apiClient.post(
            SmartEndpoints.aiFormatComplaint,
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{'unexpected': 'payload'},
          ),
        );

        await expectLater(
          repository.formatComplaint(
            rawDescription: 'We need urgent medical support at Shelter B.',
          ),
          throwsA(isA<SmartInvalidResponseException>()),
        );
      },
    );

    test(
      'queues user-approved complaint into SQLite offline queue when device is offline',
      () async {
        connectivity.online = false;

        const approvedDraft = ComplaintDraft(
          title: 'Missing Infant Formula',
          category: 'Nutrition',
          description: 'Family at Shelter 3 has an infant needing formula.',
          suggestedUrgency: ComplaintUrgency.high,
          suggestedResponsibleOrganization: 'UNICEF Nutrition Partner',
          requestedAction: 'Deliver infant formula assessment visit.',
          sourceText: 'We need infant formula at Shelter 3.',
          languageCode: 'en',
          isUserApproved: true,
        );

        final result = await repository.submitApprovedComplaint(
          approvedDraft,
          idempotencyKey: 'idem-complaint-offline-1',
        );

        expect(result.submittedOnline, isFalse);
        final queued = await store.getSyncQueueItems();
        expect(queued, hasLength(1));
        expect(queued.single.operationType, SyncOperationType.submitComplaint);
        expect(queued.single.idempotencyKey, 'idem-complaint-offline-1');
      },
    );
  });

  group('AiComplaintScreen widget flow', () {
    testWidgets(
      'formats, allows user editing, blocks submit until approved, and displays AI failure banner gracefully',
      (tester) async {
        when(
          () => apiClient.post(
            SmartEndpoints.aiFormatComplaint,
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'title': 'Water Shortage at Al-Shati Shelter',
              'category': 'WASH',
              'description': 'No clean drinking water for 5 days.',
              'suggested_urgency': 'high',
              'suggested_responsible_organization': 'Local Water Authority',
              'requested_action': 'Dispatch water tanker.',
            },
          ),
        );

        when(
          () => apiClient.post(
            SmartEndpoints.complaints,
            body: any(named: 'body'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 201,
            data: <String, dynamic>{'id': 'CMP-401'},
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiComplaintRepositoryProvider.overrideWithValue(repository),
            ],
            child: const MaterialApp(home: AiComplaintScreen()),
          ),
        );

        await tester.enterText(
          find.byKey(const Key('ai_complaint_input')),
          'No drinking water at Al-Shati shelter for five days.',
        );
        await tester.tap(find.byKey(const Key('ai_format_button')));
        await tester.pumpAndSettle();

        expect(find.text('Water Shortage at Al-Shati Shelter'), findsOneWidget);

        // User edits title before approval
        await tester.enterText(
          find.byKey(const Key('draft_title_field')),
          'Urgent Water Shortage at Al-Shati Shelter',
        );

        // Submit button must be disabled before explicit approval checkbox
        final submitButtonBefore = tester.widget<FilledButton>(
          find.byKey(const Key('submit_approved_complaint_button')),
        );
        expect(submitButtonBefore.onPressed, isNull);

        await tester.ensureVisible(
          find.byKey(const Key('draft_approval_checkbox')),
        );
        await tester.tap(find.byKey(const Key('draft_approval_checkbox')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('submit_approved_complaint_button')),
        );
        await tester.tap(
          find.byKey(const Key('submit_approved_complaint_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ai_success_banner')), findsOneWidget);
        expect(find.textContaining('CMP-401'), findsOneWidget);

        // Verify AI failure displays friendly banner without crashing
        when(
          () => apiClient.post(
            SmartEndpoints.aiFormatComplaint,
            body: any(named: 'body'),
          ),
        ).thenThrow(
          const SmartServiceUnavailableException(
            message: 'AI Gateway offline',
          ),
        );

        await tester.enterText(
          find.byKey(const Key('ai_complaint_input')),
          'Another urgent shelter roofing leak report.',
        );
        await tester.tap(find.byKey(const Key('ai_format_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ai_error_banner')), findsOneWidget);
        expect(find.textContaining('AI Gateway offline'), findsOneWidget);
      },
    );
  });
}
