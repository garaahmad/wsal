import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wsal/app.dart';
import 'package:wsal/core/constants/app_constants.dart';
import 'package:wsal/core/routing/app_router.dart';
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

class _StubAuthRepository implements AuthRepository {
  _StubAuthRepository({this.initialSession});

  AuthSession? initialSession;

  @override
  Future<AuthSession> login(LoginRequest request) async {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {
    initialSession = null;
  }

  @override
  Future<AuthTokens?> refreshSession() async => initialSession?.tokens;

  @override
  Future<AuthSession> register(RegisterRequest request) async {
    throw UnimplementedError();
  }

  @override
  Future<AuthSession?> restoreSession() async => initialSession;
}

AuthSession _sessionForRole(UserRole role) {
  return AuthSession(
    user: UserModel(
      id: 'id-${role.wireValue}',
      fullName: 'User ${role.wireValue}',
      email: '${role.wireValue}@accessbridge.org',
      role: role,
      isVerified: true,
    ),
    tokens: AuthTokens(
      accessToken: 'token-${role.wireValue}',
      refreshToken: 'refresh-${role.wireValue}',
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
    ),
  );
}

void main() {
  group('RoleGuard unit tests', () {
    test('keeps user on splash while bootstrapping', () {
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.login,
          authStatus: AuthStatus.initial,
          userRole: null,
          onboardingCompleted: true,
        ),
        RouteNames.splash,
      );
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.splash,
          authStatus: AuthStatus.initial,
          userRole: null,
          onboardingCompleted: true,
        ),
        isNull,
      );
    });

    test('redirects unauthenticated first-time user to onboarding', () {
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.splash,
          authStatus: AuthStatus.unauthenticated,
          userRole: null,
          onboardingCompleted: false,
        ),
        RouteNames.onboarding,
      );
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.beneficiaryDashboard,
          authStatus: AuthStatus.unauthenticated,
          userRole: null,
          onboardingCompleted: false,
        ),
        RouteNames.onboarding,
      );
    });

    test('guards protected routes for unauthenticated users after onboarding', () {
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.superAdminDashboard,
          authStatus: AuthStatus.unauthenticated,
          userRole: null,
          onboardingCompleted: true,
        ),
        RouteNames.login,
      );
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.profile,
          authStatus: AuthStatus.unauthenticated,
          userRole: null,
          onboardingCompleted: true,
        ),
        RouteNames.login,
      );
      expect(
        RoleGuard.evaluateRedirect(
          location: RouteNames.register,
          authStatus: AuthStatus.unauthenticated,
          userRole: null,
          onboardingCompleted: true,
        ),
        isNull,
      );
    });

    test('enforces strict role-to-dashboard isolation for all 5 roles', () {
      for (final activeRole in UserRole.values) {
        // Redirects auth & splash routes to own dashboard.
        expect(
          RoleGuard.evaluateRedirect(
            location: RouteNames.login,
            authStatus: AuthStatus.authenticated,
            userRole: activeRole,
            onboardingCompleted: true,
          ),
          activeRole.dashboardPath,
        );

        // Allows own dashboard and shared routes.
        expect(
          RoleGuard.evaluateRedirect(
            location: activeRole.dashboardPath,
            authStatus: AuthStatus.authenticated,
            userRole: activeRole,
            onboardingCompleted: true,
          ),
          isNull,
        );
        for (final shared in RouteNames.sharedAuthenticatedRoutes) {
          expect(
            RoleGuard.evaluateRedirect(
              location: shared,
              authStatus: AuthStatus.authenticated,
              userRole: activeRole,
              onboardingCompleted: true,
            ),
            isNull,
          );
        }

        // Blocks every other role's dashboard with /access-denied.
        for (final otherRole in UserRole.values) {
          if (otherRole == activeRole) continue;
          expect(
            RoleGuard.evaluateRedirect(
              location: otherRole.dashboardPath,
              authStatus: AuthStatus.authenticated,
              userRole: activeRole,
              onboardingCompleted: true,
            ),
            RouteNames.accessDenied,
            reason: '${activeRole.wireValue} must not access '
                '${otherRole.dashboardPath}',
          );
        }
      }
    });
  });

  group('GoRouter & role-based navigation widget tests', () {
    testWidgets('first launch shows onboarding then navigates to login on skip', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureStorageProvider.overrideWithValue(
              InMemorySecureStorageService(),
            ),
            authRepositoryProvider.overrideWithValue(_StubAuthRepository()),
          ],
          child: const AccessBridgeApp(),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('onboarding_skip_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_skip_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
      expect(prefs.getBool(AppConstants.onboardingCompletedKey), isTrue);
    });

    final roleExpectedKeys = <UserRole, Key>{
      UserRole.superAdmin: const Key('super_admin_dashboard'),
      UserRole.shelterManager: const Key('shelter_manager_dashboard'),
      UserRole.organizationManager: const Key('organization_manager_dashboard'),
      UserRole.fieldWorker: const Key('field_worker_dashboard'),
      UserRole.beneficiary: const Key('beneficiary_dashboard'),
    };

    for (final entry in roleExpectedKeys.entries) {
      testWidgets('routes ${entry.key.wireValue} to dedicated dashboard', (
        tester,
      ) async {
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
                _StubAuthRepository(initialSession: _sessionForRole(entry.key)),
              ),
            ],
            child: const AccessBridgeApp(),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byKey(entry.value), findsOneWidget);
        expect(
          find.byKey(const Key('authenticated_navigation_bar')),
          findsOneWidget,
        );
      });
    }

    testWidgets(
      'redirects cross-role dashboard attempt to AccessDeniedScreen and recovers',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppConstants.onboardingCompletedKey: true,
        });
        final prefs = await SharedPreferences.getInstance();

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureStorageProvider.overrideWithValue(
              InMemorySecureStorageService(),
            ),
            authRepositoryProvider.overrideWithValue(
              _StubAuthRepository(
                initialSession: _sessionForRole(UserRole.beneficiary),
              ),
            ),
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
        expect(find.byKey(const Key('beneficiary_dashboard')), findsOneWidget);

        // Attempt to open Super Admin dashboard as Beneficiary.
        container.read(appRouterProvider).go(RouteNames.superAdminDashboard);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('access_denied_view')), findsOneWidget);

        // Return safely to own dashboard.
        await tester.tap(find.text('Go to my dashboard'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('beneficiary_dashboard')), findsOneWidget);
      },
    );

    testWidgets('authenticated shell navigates across Notifications, Profile, and Settings', (
      tester,
    ) async {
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
              _StubAuthRepository(
                initialSession: _sessionForRole(UserRole.fieldWorker),
              ),
            ),
          ],
          child: const AccessBridgeApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('field_worker_dashboard')), findsOneWidget);

      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Account details'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile_sign_out_button')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('profile_sign_out_button')), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('authenticated_navigation_bar')),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_language_selector')),
        findsOneWidget,
      );
    });
  });
}
