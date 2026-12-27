import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/network/dio_provider.dart';
import 'package:wsal/features/beneficiary_registration/presentation/beneficiary_registration_screen.dart';
import 'package:wsal/features/needs/presentation/needs_list_screen.dart';
import 'package:wsal/features/needs/presentation/register_need_screen.dart';
import 'package:wsal/features/service_requests/presentation/create_service_request_screen.dart';
import 'package:wsal/features/service_requests/presentation/service_requests_screen.dart';
import 'package:wsal/shared/models/feature_models.dart';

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
  return dio;
}

Widget _wrapTestApp(Widget home) {
  return ProviderScope(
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
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  );
}

void main() {
  testWidgets(
    'Beneficiary Registration validates required fields, supports adding household members, consent, and emits unique ref#',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapTestApp(const BeneficiaryRegistrationScreen()),
      );
      await tester.pumpAndSettle();

      // Fill family information
      await tester.enterText(
        find.byKey(const Key('reg_head_name')),
        'Ahmad Al-Khatib',
      );
      await tester.enterText(
        find.byKey(const Key('reg_family_name')),
        'Al-Khatib',
      );

      // Add a household member via dialog
      await tester.ensureVisible(find.byKey(const Key('reg_add_member_btn')));
      await tester.tap(find.byKey(const Key('reg_add_member_btn')));
      await tester.pumpAndSettle();

      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(dialogFields.at(0), 'Lina Al-Khatib');
      await tester.enterText(dialogFields.at(1), 'Daughter');
      await tester.enterText(dialogFields.at(2), '9');
      await tester.tap(find.text('Add Member'));
      await tester.pumpAndSettle();

      expect(find.text('Lina Al-Khatib'), findsOneWidget);

      // Enter phone contact
      await tester.ensureVisible(find.byKey(const Key('reg_phone')));
      await tester.enterText(
        find.byKey(const Key('reg_phone')),
        '+970 59 555 1234',
      );

      // Grant required data storage consent
      await tester.ensureVisible(find.byKey(const Key('reg_consent_storage')));
      await tester.tap(find.byKey(const Key('reg_consent_storage')));
      await tester.pumpAndSettle();

      // Submit registration
      await tester.ensureVisible(find.byKey(const Key('reg_submit_btn')));
      await tester.tap(find.byKey(const Key('reg_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Beneficiary Registered Successfully'), findsOneWidget);
      expect(find.text('Unique Beneficiary Reference Number'), findsOneWidget);
    },
  );

  testWidgets('Needs Management lists needs and validates new need submission', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapTestApp(const NeedsListScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Needs Management'), findsOneWidget);
    expect(find.text('ND-2026-101'), findsOneWidget);

    // Register Need validation test
    await tester.pumpWidget(_wrapTestApp(const RegisterNeedScreen()));
    await tester.pumpAndSettle();

    // Too-short description triggers validator
    await tester.enterText(find.byKey(const Key('need_description_field')), 'Short');
    await tester.ensureVisible(find.byKey(const Key('need_submit_btn')));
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
      expect(find.text('Chronic Care & Prescription Consultation'), findsOneWidget);

      await tester.pumpWidget(_wrapTestApp(const CreateServiceRequestScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Healthcare'), findsOneWidget);
      expect(find.text('Education'), findsOneWidget);
      expect(find.text('Legal Assistance'), findsOneWidget);
      expect(find.text('Psychological Support'), findsOneWidget);
      expect(find.text('Accessibility Services'), findsOneWidget);
      expect(find.text('Other Humanitarian Services'), findsOneWidget);
    },
  );
}
