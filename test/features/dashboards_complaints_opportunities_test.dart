import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/errors/app_exception.dart';
import 'package:wsal/core/localization/app_localizations.dart';
import 'package:wsal/core/network/dio_client.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/auth/data/models/auth_requests.dart';
import 'package:wsal/features/auth/data/models/auth_session.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/features/auth/domain/repositories/auth_repository.dart';
import 'package:wsal/features/auth/presentation/providers/auth_controller.dart';
import 'package:wsal/features/complaints/presentation/confidential_complaints_screen.dart';
import 'package:wsal/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:wsal/features/opportunities/presentation/opportunities_screen.dart';
import 'package:wsal/shared/data/access_bridge_repository.dart';
import 'package:wsal/shared/models/feature_models.dart';
import 'package:wsal/shared/models/user_model.dart';
import 'package:wsal/shared/models/user_role.dart';
import 'package:wsal/shared/providers/app_providers.dart';
import 'package:wsal/shared/services/session_event_bus.dart';

class _MockDio extends Mock implements Dio {}

class _StubAuthRepo implements AuthRepository {
  _StubAuthRepo(this.role);

  UserRole role;

  AuthSession _session() => AuthSession(
    user: UserModel(
      id: 'usr-${role.wireValue}',
      fullName: 'Tester ${role.wireValue}',
      email: '${role.wireValue}@accessbridge.org',
      role: role,
      isVerified: true,
    ),
    tokens: const AuthTokens(accessToken: 'tok'),
  );

  @override
  Future<AuthSession> login(LoginRequest request) async => _session();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthTokens?> refreshSession() async => null;

  @override
  Future<AuthSession> register(RegisterRequest request) async => _session();

  @override
  Future<AuthSession?> restoreSession() async => _session();
}

DioClient _offlineDioClient() {
  final dio = _MockDio();
  when(() => dio.options).thenReturn(BaseOptions());
  when(() => dio.interceptors).thenReturn(Interceptors());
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
  return DioClient(
    config: const AppConfig(
      environment: AppEnvironment.development,
      apiBaseUrl: 'http://localhost:8000/api/v1',
    ),
    tokenManager: TokenManager(InMemorySecureStorageService()),
    sessionEventBus: SessionEventBus(),
    dio: dio,
  );
}

void main() {
  group('Confidential Complaints privacy & RBAC enforcement', () {
    test(
      'Repository strictly forbids unauthorized roles from reading confidential complaints queue',
      () async {
        final client = _offlineDioClient();
        final repo = AccessBridgeRepository(
          dio: client.dio,
          config: const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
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

        final allowed = await repo.fetchAuthorizedConfidentialQueue(
          UserRole.superAdmin,
        );
        expect(allowed.data, isNotEmpty);
      },
    );

    testWidgets(
      'Submits anonymous complaint, returns private ref, tracks status without identity, and restricts Oversight tab to Super Admin',
      (WidgetTester tester) async {
        final authRepo = _StubAuthRepo(UserRole.beneficiary);
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                environment: AppEnvironment.development,
                apiBaseUrl: 'http://localhost:8000/api/v1',
              ),
            ),
            dioClientProvider.overrideWithValue(_offlineDioClient()),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
        );
        addTearDown(container.dispose);

        await container.read(authControllerProvider.notifier).bootstrapSession();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: <LocalizationsDelegate<dynamic>>[
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: ConfidentialComplaintsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Oversight'), findsNothing);

        await tester.enterText(
          find.byKey(const Key('complaint_description_field')),
          'Queue at water station needs priority line for seniors and wheelchair users.',
        );
        await tester.ensureVisible(
          find.byKey(const Key('complaint_submit_btn')),
        );
        await tester.tap(find.byKey(const Key('complaint_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('complaint_tracking_ref')), findsOneWidget);
        final refText = tester
            .widget<SelectableText>(
              find.byKey(const Key('complaint_tracking_ref')),
            )
            .data!;
        expect(refText, startsWith('CMP-'));

        await tester.tap(find.text('Track Status'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('complaint_track_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('Reporter Identity: Protected / Anonymous'),
          findsOneWidget,
        );

        // Authorized Super Admin session unlocks Oversight tab
        authRepo.role = UserRole.superAdmin;
        await container
            .read(authControllerProvider.notifier)
            .bootstrapSession(force: true);
        await tester.pumpAndSettle();
        expect(find.text('Oversight'), findsOneWidget);
      },
    );
  });

  group('Opportunities truthful status tracking', () {
    test(
      'Opening an opportunity URL records externalLinkOpened and NEVER claims confirmedSubmitted',
      () async {
        final client = _offlineDioClient();
        final repo = AccessBridgeRepository(
          dio: client.dio,
          config: const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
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

    testWidgets(
      'Opportunities screen displays registration shortcut and available opportunities',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWithValue(
                const AppConfig(
                  environment: AppEnvironment.development,
                  apiBaseUrl: 'http://localhost:8000/api/v1',
                ),
              ),
              dioClientProvider.overrideWithValue(_offlineDioClient()),
            ],
            child: const MaterialApp(
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: <LocalizationsDelegate<dynamic>>[
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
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
      },
    );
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
            builder: (_, _) => const Scaffold(body: NotificationsScreen()),
          ),
          GoRoute(
            path: '/service-requests/:id',
            builder: (_, state) {
              navigatedTo = '/service-requests/${state.pathParameters['id']}';
              return Scaffold(
                body: Text('DeepLinked:${state.pathParameters['id']}'),
              );
            },
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(
              environment: AppEnvironment.development,
              apiBaseUrl: 'http://localhost:8000/api/v1',
            ),
          ),
          dioClientProvider.overrideWithValue(_offlineDioClient()),
          authRepositoryProvider.overrideWithValue(
            _StubAuthRepo(UserRole.beneficiary),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrapSession();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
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
