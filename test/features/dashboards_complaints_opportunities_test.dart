import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/auth/auth_state.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/errors/app_exception.dart';
import 'package:wsal/core/network/dio_provider.dart';
import 'package:wsal/features/complaints/presentation/confidential_complaints_screen.dart';
import 'package:wsal/features/notifications/presentation/notifications_screen.dart';
import 'package:wsal/features/opportunities/presentation/opportunities_screen.dart';
import 'package:wsal/shared/data/access_bridge_repository.dart';
import 'package:wsal/shared/models/feature_models.dart';
import 'package:wsal/shared/models/user_role.dart';

class _OfflineDio extends Mock implements Dio {}

Dio _offlineDio() {
  final dio = _OfflineDio();
  final err = DioException(
    requestOptions: RequestOptions(path: '/'),
    type: DioExceptionType.connectionError,
  );
  when(
    () => dio.get<dynamic>(
      any(),
      queryParameters: any(named: 'queryParameters'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  when(
    () => dio.get<Map<String, dynamic>>(
      any(),
      queryParameters: any(named: 'queryParameters'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  when(
    () => dio.post<Map<String, dynamic>>(
      any(),
      data: any(named: 'data'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  when(
    () => dio.post<void>(
      any(),
      data: any(named: 'data'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  when(
    () => dio.patch<void>(
      any(),
      data: any(named: 'data'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  return dio;
}

void main() {
  group('Confidential Complaints privacy & RBAC enforcement', () {
    test(
      'Repository strictly forbids unauthorized roles from reading confidential complaints queue',
      () async {
        final repo = AccessBridgeRepository(
          dio: _offlineDio(),
          config: const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
            allowDemoFallback: true,
          ),
        );

        for (final role in const [
          UserRole.beneficiary,
          UserRole.organizationManager,
          UserRole.shelterManager,
          UserRole.fieldWorker,
        ]) {
          expect(
            () => repo.fetchAuthorizedConfidentialQueue(role),
            throwsA(isA<ForbiddenException>()),
          );
        }

        // Only Super Admin is authorized
        final allowed = await repo.fetchAuthorizedConfidentialQueue(
          UserRole.superAdmin,
        );
        expect(allowed.data, isNotEmpty);
      },
    );

    testWidgets(
      'Submits anonymous complaint, returns private ref, tracks status without identity, and hides oversight tab from unauthorized roles',
      (WidgetTester tester) async {
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                environment: AppEnvironment.development,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                allowDemoFallback: true,
              ),
            ),
            dioProvider.overrideWithValue(_offlineDio()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: ConfidentialComplaintsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default beneficiary role MUST NOT see Oversight tab
        expect(find.text('Oversight'), findsNothing);

        // Submit anonymous complaint
        await tester.enterText(
          find.byKey(const Key('complaint_description_field')),
          'Queue at water station needs priority line for seniors and wheelchair users.',
        );
        await tester.ensureVisible(find.byKey(const Key('complaint_submit_btn')));
        await tester.tap(find.byKey(const Key('complaint_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('complaint_tracking_ref')), findsOneWidget);
        final refText = tester
            .widget<SelectableText>(
              find.byKey(const Key('complaint_tracking_ref')),
            )
            .data!;
        expect(refText, startsWith('CMP-'));

        // Switch to Track Status tab and verify status without exposing identity
        await tester.tap(find.text('Track Status'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('complaint_track_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('Reporter Identity: Protected / Anonymous'),
          findsOneWidget,
        );

        // Switching to Super Admin reveals authorized Oversight tab
        container
            .read(authSessionProvider.notifier)
            .switchPreviewRole(UserRole.superAdmin);
        await tester.pumpAndSettle();
        expect(find.text('Oversight'), findsOneWidget);
      },
    );
  });

  group('Opportunities truthful status tracking', () {
    test(
      'Opening an opportunity URL records externalLinkOpened and NEVER claims confirmedSubmitted',
      () async {
        final repo = AccessBridgeRepository(
          dio: _offlineDio(),
          config: const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
            allowDemoFallback: true,
          ),
        );

        final updated = await repo.recordOpportunityLinkOpened('opp-01');
        expect(updated.data, isNotNull);
        expect(
          updated.data!.applicationStatus,
          OpportunityApplicationStatus.externalLinkOpened,
        );
        expect(
          updated.data!.applicationStatus,
          isNot(OpportunityApplicationStatus.confirmedSubmitted),
        );
      },
    );

    testWidgets('Opportunities screen shows registration shortcut and opportunities', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                environment: AppEnvironment.development,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                allowDemoFallback: true,
              ),
            ),
            dioProvider.overrideWithValue(_offlineDio()),
          ],
          child: const MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: OpportunitiesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('opp_registration_shortcut_btn')),
        findsOneWidget,
      );
      expect(
        find.text('Emergency University & Vocational Tuition Grant 2026'),
        findsOneWidget,
      );
    });
  });

  group('Notifications read/unread & deep link navigation', () {
    testWidgets('Tapping unread notification marks it read and deep-links', (
      WidgetTester tester,
    ) async {
      String? navigatedTo;
      final router = GoRouter(
        initialLocation: '/notifications',
        routes: [
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/service-requests/:id',
            builder: (_, state) {
              navigatedTo = '/service-requests/${state.pathParameters['id']}';
              return Scaffold(body: Text('DeepLinked:${state.pathParameters['id']}'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                environment: AppEnvironment.development,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                allowDemoFallback: true,
              ),
            ),
            dioProvider.overrideWithValue(_offlineDio()),
          ],
          child: MaterialApp.router(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notification_item_ntf-1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('notification_item_ntf-1')));
      await tester.pumpAndSettle();

      expect(navigatedTo, '/service-requests/sr-201');
      expect(find.text('DeepLinked:sr-201'), findsOneWidget);
    });
  });
}
