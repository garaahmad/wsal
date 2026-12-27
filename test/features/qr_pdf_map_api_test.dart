import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/errors/app_exception.dart';
import 'package:wsal/core/localization/app_localizations.dart';
import 'package:wsal/core/network/auth_interceptor.dart';
import 'package:wsal/core/network/dio_client.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/map/presentation/service_map_screen.dart';
import 'package:wsal/features/pdf_export/presentation/pdf_export_screen.dart';
import 'package:wsal/features/pdf_export/services/pdf_report_service.dart';
import 'package:wsal/features/qr/presentation/beneficiary_qr_screen.dart';
import 'package:wsal/features/qr/presentation/qr_scanner_screen.dart';
import 'package:wsal/features/shared/api/feature_api_endpoints.dart';
import 'package:wsal/shared/data/access_bridge_repository.dart';
import 'package:wsal/shared/data/demo_fallback_data.dart';
import 'package:wsal/shared/models/feature_models.dart';
import 'package:wsal/shared/providers/app_providers.dart';
import 'package:wsal/shared/services/session_event_bus.dart';

class _MockDio extends Mock implements Dio {}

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
  group('PDF Export (Arabic RTL & English LTR)', () {
    test(
      'Generates valid %PDF- bytes for Beneficiary, Aid History, and Request Summary in AR and EN',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final demo = DemoFallbackStore();
        final dashboard = BeneficiaryDashboardData(
          profile: demo.beneficiaryProfile,
          needs: demo.needs,
          serviceRequests: demo.serviceRequests,
          aidHistory: demo.aidHistory,
          unreadNotifications: 2,
        );
        const service = PdfReportService();

        for (final type in PdfReportType.values) {
          for (final locale in const [Locale('en'), Locale('ar')]) {
            final bytes = await service.buildReport(
              type: type,
              locale: locale,
              dashboardData: dashboard,
            );
            expect(bytes.length, greaterThan(1000));
            final header = ascii.decode(bytes.sublist(0, 5));
            expect(header, '%PDF-');
          }
        }
      },
    );

    testWidgets('PdfExportScreen renders report options and AR/EN selector', (
      WidgetTester tester,
    ) async {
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
            home: PdfExportScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Beneficiary Report'), findsOneWidget);
      expect(find.text('Aid History Report'), findsOneWidget);
      expect(find.text('Request Summary Report'), findsOneWidget);
      expect(find.text('العربية (RTL)'), findsOneWidget);
      expect(find.text('English (LTR)'), findsOneWidget);
    });
  });

  group('QR Display & Scanner Verification (Valid / Expired / Invalid)', () {
    testWidgets('BeneficiaryQrScreen displays QR widget and reference number', (
      WidgetTester tester,
    ) async {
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
            home: BeneficiaryQrScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('beneficiary_qr_widget')), findsOneWidget);
      expect(find.text('AB-2026-04829'), findsOneWidget);
    });

    testWidgets(
      'QrScannerScreen handles valid, expired, and invalid tokens cleanly',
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
              home: QrScannerScreen(enableCameraPreview: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('qr_manual_input')),
          'ABQR:V1:AB-2026-04829:VALID:1234',
        );
        await tester.tap(find.byKey(const Key('qr_verify_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_result_valid')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('qr_manual_input')),
          'ABQR:V1:AB-2026-04829:EXPIRED:1234',
        );
        await tester.tap(find.byKey(const Key('qr_verify_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_result_expired')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('qr_manual_input')),
          'CORRUPTED-QR-PAYLOAD',
        );
        await tester.tap(find.byKey(const Key('qr_verify_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('qr_result_invalid')), findsOneWidget);
      },
    );
  });

  group('Privacy-Safe Service Map (Zero Overflow + Privacy Invariant)', () {
    testWidgets(
      'ServiceMapScreen displays privacy notice, category filters, and scrollable authorized facility detail sheet without overflow',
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
              home: ServiceMapScreen(enableTileLayer: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Beneficiary locations are never displayed'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('map_toggle_view_btn')));
        await tester.pumpAndSettle();
        expect(
          find.text('Al-Amal Community Shelter (North)'),
          findsOneWidget,
        );

        await tester.tap(find.text('Al-Amal Community Shelter (North)'));
        await tester.pumpAndSettle();
        expect(find.text('Available Services'), findsOneWidget);
      },
    );
  });

  group('Live Dio API integration & strict production guard', () {
    test(
      'Uses live Dio response when backend responds (isDemoFallback == false) and strips non-authorized map entries',
      () async {
        final dio = _MockDio();
        when(
          () => dio.get<dynamic>(FeatureApiEndpoints.mapLocations),
        ).thenAnswer(
          (_) async => Response<dynamic>(
            requestOptions: RequestOptions(
              path: FeatureApiEndpoints.mapLocations,
            ),
            statusCode: 200,
            data: [
              {
                'id': 'live-1',
                'name': 'Authorized Central Clinic',
                'type': 'healthcare',
                'latitude': 31.9,
                'longitude': 35.2,
                'district_label': 'Central',
                'operating_hours': '08:00-18:00',
                'services_offered': ['Clinic'],
                'is_authorized_facility': true,
              },
              {
                'id': 'blocked-beneficiary-home',
                'name': 'Private Beneficiary Tent',
                'type': 'shelter',
                'latitude': 31.91,
                'longitude': 35.21,
                'is_authorized_facility': false,
              },
            ],
          ),
        );

        final repo = AccessBridgeRepository(
          dio: dio,
          config: const AppConfig(
            environment: AppEnvironment.production,
            apiBaseUrl: 'https://api.accessbridge.org/api/v1',
          ),
        );

        final result = await repo.fetchAuthorizedMapLocations();
        expect(result.isDemoFallback, isFalse);
        expect(result.data, hasLength(1));
        expect(result.data.first.id, 'live-1');
      },
    );

    test(
      'Production config never silently falls back to preview adapter on network error',
      () async {
        final client = _offlineDioClient();
        final repo = AccessBridgeRepository(
          dio: client.dio,
          config: const AppConfig(
            environment: AppEnvironment.production,
            apiBaseUrl: 'https://api.accessbridge.org/api/v1',
          ),
        );

        expect(() => repo.fetchNeeds(), throwsA(isA<NetworkException>()));
      },
    );

    test(
      'Anonymous complaint endpoint passes Core AuthInterceptor.skipAuthKey: true',
      () async {
        final dio = _MockDio();
        Options? capturedOptions;

        when(
          () => dio.post<Map<String, dynamic>>(
            FeatureApiEndpoints.anonymousComplaints,
            data: any(named: 'data'),
            options: any(named: 'options'),
          ),
        ).thenAnswer((invocation) async {
          capturedOptions = invocation.namedArguments[#options] as Options?;
          return Response<Map<String, dynamic>>(
            requestOptions: RequestOptions(
              path: FeatureApiEndpoints.anonymousComplaints,
            ),
            statusCode: 201,
            data: {
              'tracking_reference': 'CMP-9001-ZZ',
              'status': 'received',
              'submitted_at': DateTime.now().toIso8601String(),
              'category': 'Safeguarding',
            },
          );
        });

        final repo = AccessBridgeRepository(
          dio: dio,
          config: const AppConfig(
            environment: AppEnvironment.production,
            apiBaseUrl: 'https://api.accessbridge.org/api/v1',
          ),
        );

        final res = await repo.submitAnonymousComplaint(
          category: 'Safeguarding',
          description: 'Anonymous safeguarding report without user identity.',
        );

        expect(res.isDemoFallback, isFalse);
        expect(res.data.trackingReference, 'CMP-9001-ZZ');
        expect(capturedOptions?.extra?[AuthInterceptor.skipAuthKey], isTrue);
      },
    );
  });
}
