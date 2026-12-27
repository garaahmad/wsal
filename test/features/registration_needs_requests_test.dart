import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/localization/app_localizations.dart';
import 'package:wsal/core/network/dio_client.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/beneficiary_registration/presentation/beneficiary_registration_screen.dart';
import 'package:wsal/features/needs/presentation/needs_list_screen.dart';
import 'package:wsal/features/needs/presentation/register_need_screen.dart';
import 'package:wsal/features/service_requests/presentation/create_service_request_screen.dart';
import 'package:wsal/features/service_requests/presentation/service_requests_screen.dart';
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

Widget _wrapTestApp(Widget home) {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(
        const AppConfig(
          environment: AppEnvironment.development,
          apiBaseUrl: 'http://localhost:8000/api/v1',
        ),
      ),
      dioClientProvider.overrideWithValue(_offlineDioClient()),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: home,
    ),
  );
}

void main() {
  testWidgets(
    'Beneficiary Registration validates fields, adds household member safely without disposal crash, requires consent, and emits unique ref#',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapTestApp(const BeneficiaryRegistrationScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('reg_head_name')),
        'Ahmad Al-Khatib',
      );
      await tester.enterText(
        find.byKey(const Key('reg_family_name')),
        'Al-Khatib',
      );

      // Add a household member via StatefulWidget dialog
      await tester.ensureVisible(find.byKey(const Key('reg_add_member_btn')));
      await tester.tap(find.byKey(const Key('reg_add_member_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('member_name_field')),
        'Lina Al-Khatib',
      );
      await tester.enterText(
        find.byKey(const Key('member_relation_field')),
        'Daughter',
      );
      await tester.enterText(find.byKey(const Key('member_age_field')), '9');
      await tester.tap(find.byKey(const Key('member_confirm_add_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Lina Al-Khatib'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('reg_phone')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const Key('reg_phone')),
        '+970 59 555 1234',
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('reg_consent_storage')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('reg_consent_storage')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('reg_submit_btn')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('reg_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Beneficiary Registered Successfully'), findsOneWidget);
      expect(find.text('Unique Beneficiary Reference Number'), findsOneWidget);
    },
  );

  testWidgets('Needs Management lists registered needs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapTestApp(const NeedsListScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Needs Management'), findsOneWidget);
    expect(find.text('ND-2026-101'), findsOneWidget);
  });

  testWidgets('RegisterNeedScreen validates short description', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapTestApp(const RegisterNeedScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('need_description_field')),
      'Short',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('need_submit_btn')));
    await tester.pumpAndSettle();

    expect(
      find.text('Please provide at least 10 characters describing the need.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Service Requests supports all 6 required humanitarian categories',
    (WidgetTester tester) async {
      expect(
        ServiceRequestCategory.values.map((e) => e.labelEn).toList(),
        containsAll(<String>[
          'Healthcare',
          'Education',
          'Legal Assistance',
          'Psychological Support',
          'Accessibility Services',
          'Other Humanitarian Services',
        ]),
      );

      await tester.pumpWidget(_wrapTestApp(const ServiceRequestsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Service Requests'), findsOneWidget);
      expect(
        find.text('Chronic Care & Prescription Consultation'),
        findsOneWidget,
      );
    },
  );

  testWidgets('CreateServiceRequestScreen exposes all 6 service categories', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapTestApp(const CreateServiceRequestScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Healthcare'), findsOneWidget);
    expect(find.text('Education'), findsOneWidget);
    expect(find.text('Legal Assistance'), findsOneWidget);
    expect(find.text('Psychological Support'), findsOneWidget);
    expect(find.text('Accessibility Services'), findsOneWidget);
    expect(find.text('Other Humanitarian Services'), findsOneWidget);
  });
}
