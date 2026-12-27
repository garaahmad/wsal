import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wsal/app.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/constants/app_constants.dart';
import 'package:wsal/core/network/dio_client.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/auth/data/models/auth_requests.dart';
import 'package:wsal/features/auth/data/models/auth_session.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/features/auth/domain/repositories/auth_repository.dart';
import 'package:wsal/features/qr/presentation/qr_scanner_screen.dart';
import 'package:wsal/features/shared/api/feature_api_endpoints.dart';
import 'package:wsal/shared/models/user_model.dart';
import 'package:wsal/shared/models/user_role.dart';
import 'package:wsal/shared/providers/app_providers.dart';
import 'package:wsal/shared/services/session_event_bus.dart';

class _MockDio extends Mock implements Dio {}

class _JourneyAuthRepository implements AuthRepository {
  _JourneyAuthRepository(this.role);

  final UserRole role;

  @override
  Future<AuthSession> login(LoginRequest request) async {
    return AuthSession(
      user: UserModel(
        id: 'user-${role.wireValue}',
        fullName: 'Journey User (${role.wireValue})',
        email: request.email,
        role: role,
        organizationName: role == UserRole.organizationManager
            ? 'ReliefCare Medical & Aid'
            : null,
        shelterName: 'Al-Amal Community Shelter (North)',
        isVerified: true,
      ),
      tokens: const AuthTokens(
        accessToken: 'jwt-journey-access',
        refreshToken: 'jwt-journey-refresh',
      ),
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthTokens?> refreshSession() async => null;

  @override
  Future<AuthSession> register(RegisterRequest request) async =>
      throw UnimplementedError();

  @override
  Future<AuthSession?> restoreSession() async => null;
}

DioClient _buildOfflineDioClient() {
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

Future<void> _performLogin(
  WidgetTester tester, {
  required UserRole role,
  String email = 'user@accessbridge.org',
  bool startArabic = false,
  DioClient? dioClient,
}) async {
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues(<String, Object>{
    AppConstants.onboardingCompletedKey: true,
    if (startArabic) AppConstants.localeCodeKey: 'ar',
  });
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        secureStorageProvider.overrideWithValue(InMemorySecureStorageService()),
        appConfigProvider.overrideWithValue(
          const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
          ),
        ),
        dioClientProvider.overrideWithValue(
          dioClient ?? _buildOfflineDioClient(),
        ),
        authRepositoryProvider.overrideWithValue(_JourneyAuthRepository(role)),
      ],
      child: const AccessBridgeApp(),
    ),
  );
  await tester.pumpAndSettle();

  await tester.enterText(find.byKey(const Key('login_email_field')), email);
  await tester.enterText(
    find.byKey(const Key('login_password_field')),
    'StrongPass1',
  );
  await tester.tap(find.byKey(const Key('login_submit_button')));
  await tester.pumpAndSettle();
}

void main() {
  group('Phase 4 End-to-End Functional User Journeys (Core + Features)', () {
    testWidgets(
      'Journey A: Login → Beneficiary Dashboard → Register Need → Submit → Track Status (EN LTR & AR RTL)',
      (WidgetTester tester) async {
        await _performLogin(
          tester,
          role: UserRole.beneficiary,
          email: 'layla@accessbridge.org',
        );

        expect(find.byKey(const Key('beneficiary_dashboard')), findsOneWidget);
        expect(find.byKey(const Key('beneficiary_ref_number')), findsOneWidget);

        // Tap Register Need quick action
        await tester.scrollUntilVisible(
          find.byKey(const Key('quick_register_need')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('quick_register_need')));
        await tester.pumpAndSettle();

        // Fill and submit new need
        await tester.enterText(
          find.byKey(const Key('need_description_field')),
          'Urgent asthma inhaler refill required for 7-year-old child.',
        );
        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('need_submit_btn')));
        await tester.pumpAndSettle();

        // Back on Beneficiary Dashboard — newly registered need appears and opens detail tracking
        expect(find.byKey(const Key('beneficiary_dashboard')), findsOneWidget);
        await tester.scrollUntilVisible(
          find.textContaining('asthma inhaler refill'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.textContaining('asthma inhaler refill'));
        await tester.pumpAndSettle();

        expect(find.text('Need Status & Details'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Request Status Timeline'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Request Status Timeline'), findsOneWidget);
        expect(find.text('Submitted'), findsWidgets);
      },
    );

    testWidgets(
      'Journey B: Login → Submit Confidential Complaint → Receive Reference → Track Status',
      (WidgetTester tester) async {
        await _performLogin(
          tester,
          role: UserRole.beneficiary,
          email: 'beneficiary@accessbridge.org',
        );

        await tester.ensureVisible(
          find.byKey(const Key('quick_confidential_complaint')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('quick_confidential_complaint')));
        await tester.pumpAndSettle();

        // Unauthorized beneficiary must NOT see Oversight tab
        expect(find.text('Oversight'), findsNothing);

        await tester.enterText(
          find.byKey(const Key('complaint_description_field')),
          'Confidential report requesting step-free access at distribution desk.',
        );
        await tester.ensureVisible(
          find.byKey(const Key('complaint_submit_btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('complaint_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('complaint_tracking_ref')), findsOneWidget);

        // Track status privately
        await tester.tap(find.text('Track Status'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('complaint_track_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('Reporter Identity: Protected / Anonymous'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Journey C: Organization Login → View Referrals → Review Request → Update Status',
      (WidgetTester tester) async {
        await _performLogin(
          tester,
          role: UserRole.organizationManager,
          email: 'rami@reliefcare.org',
        );

        expect(
          find.byKey(const Key('organization_manager_dashboard')),
          findsOneWidget,
        );

        // Scroll to Incoming Referral ref-401 and transition Referred -> In Progress -> Fulfilled
        await tester.scrollUntilVisible(
          find.byKey(const Key('org_referral_action_ref-401')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const Key('org_referral_action_ref-401')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Accept & Start'), findsWidgets);

        await tester.tap(find.byKey(const Key('org_referral_action_ref-401')));
        await tester.pumpAndSettle();
        expect(find.text('Mark Fulfilled'), findsWidgets);

        await tester.ensureVisible(
          find.byKey(const Key('org_referral_action_ref-401')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('org_referral_action_ref-401')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('org_referral_action_ref-401')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Journey D: Shelter Manager Login → View Statistics → Review & Resolve Potential Duplicates',
      (WidgetTester tester) async {
        await _performLogin(
          tester,
          role: UserRole.shelterManager,
          email: 'samira@shelter.org',
        );

        expect(
          find.byKey(const Key('shelter_manager_dashboard')),
          findsOneWidget,
        );
        expect(find.text('Registered Families'), findsWidgets);
        expect(find.text('Potential Duplicates'), findsWidgets);

        await tester.scrollUntilVisible(
          find.byKey(const Key('shelter_dup_merge_dup-01')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const Key('shelter_dup_merge_dup-01')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('shelter_dup_merge_dup-01')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('shelter_duplicate_resolved_dup-01')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Journey E: Scan QR → Backend Verification via Core DioClient → Display Authorized Beneficiary Info',
      (WidgetTester tester) async {
        final mockDio = _MockDio();
        when(() => mockDio.options).thenReturn(BaseOptions());
        when(() => mockDio.interceptors).thenReturn(Interceptors());
        when(
          () => mockDio.post<Map<String, dynamic>>(
            FeatureApiEndpoints.verifyQrToken,
            data: any(named: 'data'),
          ),
        ).thenAnswer(
          (_) async => Response<Map<String, dynamic>>(
            requestOptions: RequestOptions(
              path: FeatureApiEndpoints.verifyQrToken,
            ),
            statusCode: 200,
            data: <String, dynamic>{
              'status': 'valid',
              'message': 'Verified by backend service.',
              'beneficiary_ref': 'AB-2026-04829',
              'beneficiary_name': 'Layla Al-Mansour',
              'shelter_name': 'Al-Amal Community Shelter (North)',
              'household_size': 5,
              'verified_at': DateTime.now().toIso8601String(),
            },
          ),
        );

        final client = DioClient(
          config: const AppConfig(
            environment: AppEnvironment.production,
            apiBaseUrl: 'https://api.accessbridge.org/api/v1',
          ),
          tokenManager: TokenManager(InMemorySecureStorageService()),
          sessionEventBus: SessionEventBus(),
          dio: mockDio,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWithValue(client.config),
              dioClientProvider.overrideWithValue(client),
            ],
            child: const MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: QrScannerScreen(enableCameraPreview: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('qr_manual_input')),
          'ABQR:V1:AB-2026-04829:LIVE_SIGNED',
        );
        await tester.tap(find.byKey(const Key('qr_verify_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('qr_result_valid')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('qr_result_valid')),
            matching: find.textContaining('Layla Al-Mansour'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('qr_result_valid')),
            matching: find.textContaining('AB-2026-04829'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Arabic RTL verification: Beneficiary Dashboard renders cleanly right-to-left',
      (WidgetTester tester) async {
        await _performLogin(
          tester,
          role: UserRole.beneficiary,
          email: 'arabic@accessbridge.org',
          startArabic: true,
        );

        expect(find.byKey(const Key('beneficiary_dashboard')), findsOneWidget);
        final dir = Directionality.of(
          tester.element(find.byKey(const Key('beneficiary_ref_number'))),
        );
        expect(dir, TextDirection.rtl);
        expect(find.text('الرقم المرجعي للمستفيد'), findsOneWidget);
      },
    );
  });
}
