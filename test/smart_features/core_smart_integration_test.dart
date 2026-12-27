import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wsal/app.dart';
import 'package:wsal/core/constants/app_constants.dart';
import 'package:wsal/core/routing/role_guard.dart';
import 'package:wsal/core/routing/route_names.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/features/auth/data/models/auth_requests.dart';
import 'package:wsal/features/auth/data/models/auth_session.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/features/auth/domain/repositories/auth_repository.dart';
import 'package:wsal/features/auth/presentation/providers/auth_controller.dart';
import 'package:wsal/shared/models/user_model.dart';
import 'package:wsal/shared/models/user_role.dart';
import 'package:wsal/shared/providers/app_providers.dart';
import 'package:wsal/smart_features/smart_features.dart';

class _SessionAuthRepository implements AuthRepository {
  _SessionAuthRepository(this._session);

  final AuthSession _session;

  @override
  Future<AuthSession> login(LoginRequest request) async => _session;

  @override
  Future<AuthSession> register(RegisterRequest request) async => _session;

  @override
  Future<void> logout() async {}

  @override
  Future<AuthTokens?> refreshSession() async => _session.tokens;

  @override
  Future<AuthSession?> restoreSession() async => _session;
}

AuthSession _buildSession(UserRole role) {
  return AuthSession(
    user: UserModel(
      id: 'usr-${role.wireValue}',
      fullName: 'AccessBridge ${role.wireValue}',
      email: '${role.wireValue}@accessbridge.org',
      role: role,
      organizationName: 'Mercy Relief Network',
      isVerified: true,
    ),
    tokens: const AuthTokens(accessToken: 'jwt-core-token'),
  );
}

void main() {
  group('Flutter Core + Smart Features integration', () {
    test(
      'smartDioProvider delegates directly to Core dioClientProvider without duplicating Dio',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureStorageProvider.overrideWithValue(
              InMemorySecureStorageService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final coreDio = container.read(dioClientProvider).dio;
        final smartDio = container.read(smartDioProvider);
        expect(identical(smartDio, coreDio), isTrue);
      },
    );

    test(
      'RoleGuard permits staff on all smart routes and restricts beneficiary away from staff-only OCR/offline/analytics routes',
      () {
        for (final route in RouteNames.staffSmartRoutes) {
          expect(
            RoleGuard.canAccessPath(
              location: route,
              userRole: UserRole.fieldWorker,
            ),
            isTrue,
          );
          expect(
            RoleGuard.canAccessPath(
              location: route,
              userRole: UserRole.beneficiary,
            ),
            isFalse,
          );
          expect(
            RoleGuard.evaluateRedirect(
              location: route,
              authStatus: AuthStatus.authenticated,
              userRole: UserRole.beneficiary,
              onboardingCompleted: true,
            ),
            RouteNames.accessDenied,
          );
        }

        // Shared smart routes remain open to beneficiaries
        for (final route in const <String>[
          RouteNames.smartHub,
          RouteNames.smartAiComplaint,
          RouteNames.smartQrSecurity,
          RouteNames.smartNotifications,
          RouteNames.smartOperationalMap,
        ]) {
          expect(
            RoleGuard.canAccessPath(
              location: route,
              userRole: UserRole.beneficiary,
            ),
            isTrue,
          );
        }
      },
    );

    testWidgets(
      'authenticated field worker navigates from Core DashboardShell to Smart Hub and OCR screen',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppConstants.onboardingCompletedKey: true,
        });
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureStorageProvider.overrideWithValue(
                InMemorySecureStorageService(),
              ),
              authRepositoryProvider.overrideWithValue(
                _SessionAuthRepository(_buildSession(UserRole.fieldWorker)),
              ),
            ],
            child: const AccessBridgeApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('field_worker_dashboard')), findsOneWidget);
        expect(
          find.byKey(const Key('open_smart_tools_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('open_smart_tools_button')));
        await tester.pumpAndSettle();

        expect(find.text('AccessBridge Smart Modules'), findsOneWidget);
        expect(find.text('OCR Document Import'), findsOneWidget);
        expect(find.text('Offline Field Forms'), findsOneWidget);
        expect(find.text('AI Complaint Formatter'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('smart_hub_tile_${SmartFeaturePaths.ocrImport}')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Gemini AI Document Import'), findsOneWidget);
      },
    );

    testWidgets(
      'authenticated beneficiary sees only beneficiary-safe smart modules in Smart Hub',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppConstants.onboardingCompletedKey: true,
        });
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureStorageProvider.overrideWithValue(
                InMemorySecureStorageService(),
              ),
              authRepositoryProvider.overrideWithValue(
                _SessionAuthRepository(_buildSession(UserRole.beneficiary)),
              ),
            ],
            child: const AccessBridgeApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_smart_tools_button')));
        await tester.pumpAndSettle();

        expect(find.text('AI Complaint Formatter'), findsOneWidget);
        expect(find.text('Secure QR Verification'), findsOneWidget);
        expect(find.text('Operational Map'), findsOneWidget);
        expect(find.text('OCR Document Import'), findsNothing);
        expect(find.text('Offline Field Forms'), findsNothing);
      },
    );
  });
}
