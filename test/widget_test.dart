import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/auth/auth_state.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/network/dio_provider.dart';
import 'package:wsal/main.dart';
import 'package:wsal/shared/models/user_role.dart';

class _OfflineDio extends Mock implements Dio {}

Dio _makeOfflineDio() {
  final dio = _OfflineDio();
  final err = DioException(
    requestOptions: RequestOptions(path: '/'),
    type: DioExceptionType.connectionError,
  );
  when(
    () => dio.get<Map<String, dynamic>>(
      any(),
      queryParameters: any(named: 'queryParameters'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  when(
    () => dio.get<dynamic>(
      any(),
      queryParameters: any(named: 'queryParameters'),
      options: any(named: 'options'),
    ),
  ).thenThrow(err);
  return dio;
}

void main() {
  testWidgets(
    'AccessBridge launches into Beneficiary Dashboard with profile, ref#, Demo banner, and EN/AR RTL toggle',
    (WidgetTester tester) async {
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
            dioProvider.overrideWithValue(_makeOfflineDio()),
          ],
          child: const AccessBridgeApp(),
        ),
      );

      await tester.pumpAndSettle();

      // Beneficiary dashboard displays profile, unique beneficiary ref#, and Demo banner.
      expect(find.byKey(const Key('beneficiary_ref_number')), findsOneWidget);
      expect(find.text('AB-2026-04829'), findsOneWidget);
      expect(find.text('Demo Mode — Backend Unavailable'), findsOneWidget);

      // Switch to Arabic RTL and verify RTL directionality + Arabic strings.
      await tester.tap(find.byKey(const Key('shell_language_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('الوضع التجريبي — الخادم غير متصل'), findsOneWidget);
      final dir = Directionality.of(
        tester.element(find.byKey(const Key('beneficiary_ref_number'))),
      );
      expect(dir, TextDirection.rtl);
    },
  );

  testWidgets('Role switcher navigates across all role-specific dashboards', (
    WidgetTester tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: 'http://localhost:8000/api/v1',
            allowDemoFallback: true,
          ),
        ),
        dioProvider.overrideWithValue(_makeOfflineDio()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AccessBridgeApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Organization Manager Dashboard
    container
        .read(authSessionProvider.notifier)
        .switchPreviewRole(UserRole.organizationManager);
    await tester.pumpAndSettle();
    expect(find.text('Incoming Referrals'), findsWidgets);
    expect(find.text('ReliefCare Medical & Aid'), findsOneWidget);

    // Shelter Manager Dashboard
    container
        .read(authSessionProvider.notifier)
        .switchPreviewRole(UserRole.shelterManager);
    await tester.pumpAndSettle();
    expect(find.text('Registered Families'), findsWidgets);
    expect(find.text('Potential Duplicates'), findsWidgets);

    // Super Admin Dashboard
    container
        .read(authSessionProvider.notifier)
        .switchPreviewRole(UserRole.superAdmin);
    await tester.pumpAndSettle();
    expect(find.text('Field Visit Approvals'), findsOneWidget);
    expect(find.text('Coverage Gaps'), findsOneWidget);
  });
}
