import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wsal/app.dart';
import 'package:wsal/core/constants/app_constants.dart';
import 'package:wsal/core/localization/app_localizations.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/theme/app_theme.dart';
import 'package:wsal/core/widgets/widgets.dart';
import 'package:wsal/features/auth/data/models/auth_requests.dart';
import 'package:wsal/features/auth/data/models/auth_session.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/features/auth/domain/repositories/auth_repository.dart';
import 'package:wsal/shared/models/user_model.dart';
import 'package:wsal/shared/models/user_role.dart';
import 'package:wsal/shared/providers/app_providers.dart';

class _InteractiveAuthRepository implements AuthRepository {
  LoginRequest? lastLoginRequest;
  RegisterRequest? lastRegisterRequest;

  @override
  Future<AuthSession> login(LoginRequest request) async {
    lastLoginRequest = request;
    return AuthSession(
      user: UserModel(
        id: 'user-42',
        fullName: 'Tariq Al-Mansoor',
        email: request.email,
        role: UserRole.organizationManager,
        organizationName: 'Mercy Relief Network',
        isVerified: true,
      ),
      tokens: const AuthTokens(
        accessToken: 'jwt-access',
        refreshToken: 'jwt-refresh',
      ),
    );
  }

  @override
  Future<AuthSession> register(RegisterRequest request) async {
    lastRegisterRequest = request;
    return AuthSession(
      user: UserModel(
        id: 'user-99',
        fullName: request.fullName,
        email: request.email,
        role: request.requestedRole,
      ),
      tokens: const AuthTokens(accessToken: 'jwt-register'),
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthTokens?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;
}

void main() {
  group('Authentication widget tests & RTL/LTR localization', () {
    testWidgets(
      'Login validates inputs, toggles password visibility, and signs in',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppConstants.onboardingCompletedKey: true,
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _InteractiveAuthRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureStorageProvider.overrideWithValue(
                InMemorySecureStorageService(),
              ),
              authRepositoryProvider.overrideWithValue(repo),
            ],
            child: const AccessBridgeApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger validation on empty submission.
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pump();
        expect(find.text('Email address is required.'), findsOneWidget);
        expect(find.text('Password is required.'), findsOneWidget);

        // Toggle password visibility off -> on.
        EditableText findPasswordEditable() {
          return tester.widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('login_password_field')),
              matching: find.byType(EditableText),
            ),
          );
        }

        expect(findPasswordEditable().obscureText, isTrue);
        await tester.tap(find.byKey(const Key('login_password_visibility')));
        await tester.pump();
        expect(findPasswordEditable().obscureText, isFalse);

        // Fill valid credentials and sign in.
        await tester.enterText(
          find.byKey(const Key('login_email_field')),
          'tariq@mercy.org',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'StrongPass1',
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();

        expect(repo.lastLoginRequest?.email, 'tariq@mercy.org');
        expect(
          find.byKey(const Key('organization_manager_dashboard')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Registration validates password match and excludes Super Admin role',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppConstants.onboardingCompletedKey: true,
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _InteractiveAuthRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureStorageProvider.overrideWithValue(
                InMemorySecureStorageService(),
              ),
              authRepositoryProvider.overrideWithValue(repo),
            ],
            child: const AccessBridgeApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('login_go_to_register')));
        await tester.pumpAndSettle();

        // Open role dropdown and confirm Super Admin is not self-registrable.
        await tester.tap(find.byKey(const Key('register_role_dropdown')));
        await tester.pumpAndSettle();
        expect(find.text('Super Admin'), findsNothing);
        expect(find.text('Field Worker'), findsOneWidget);
        await tester.tap(find.text('Field Worker').last);
        await tester.pumpAndSettle();

        // Fill mismatched passwords to confirm validation catches it.
        await tester.enterText(
          find.byKey(const Key('register_name_field')),
          'Sara Ali',
        );
        await tester.enterText(
          find.byKey(const Key('register_email_field')),
          'sara@accessbridge.org',
        );
        await tester.enterText(
          find.byKey(const Key('register_password_field')),
          'StrongPass1',
        );
        await tester.enterText(
          find.byKey(const Key('register_confirm_password_field')),
          'DifferentPass1',
        );

        await tester.ensureVisible(
          find.byKey(const Key('register_submit_button')),
        );
        await tester.tap(find.byKey(const Key('register_submit_button')));
        await tester.pump();

        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(repo.lastRegisterRequest, isNull);
      },
    );

    testWidgets('Language toggle switches between English LTR and Arabic RTL', (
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
              _InteractiveAuthRepository(),
            ),
          ],
          child: const AccessBridgeApp(),
        ),
      );
      await tester.pumpAndSettle();

      final initialContext = tester.element(
        find.byKey(const Key('login_submit_button')),
      );
      expect(Directionality.of(initialContext), TextDirection.ltr);
      expect(find.text('Welcome back'), findsOneWidget);

      await tester.tap(find.byKey(const Key('login_language_toggle')));
      await tester.pumpAndSettle();

      final arabicContext = tester.element(
        find.byKey(const Key('login_submit_button')),
      );
      expect(Directionality.of(arabicContext), TextDirection.rtl);
      expect(find.text('مرحباً بعودتك'), findsOneWidget);
      expect(prefs.getString(AppConstants.localeCodeKey), 'ar');
    });
  });

  group('Design system widgets', () {
    Widget wrap(Widget child) {
      return MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(body: child),
      );
    }

    testWidgets('AppButton disables interaction while loading', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          AppButton(
            label: 'Submit',
            isLoading: true,
            onPressed: () => tapped = true,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      expect(tapped, isFalse);
    });

    testWidgets('AppErrorState invokes retry callback and AppEmptyState renders CTA', (
      tester,
    ) async {
      var retried = false;
      await tester.pumpWidget(
        wrap(
          AppErrorState(
            message: 'Connection lost',
            onRetry: () => retried = true,
          ),
        ),
      );

      expect(find.text('Connection lost'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retried, isTrue);

      var emptyActionPressed = false;
      await tester.pumpWidget(
        wrap(
          AppEmptyState(
            title: 'No records',
            subtitle: 'Create your first entry.',
            actionLabel: 'Add entry',
            onAction: () => emptyActionPressed = true,
          ),
        ),
      );

      await tester.tap(find.text('Add entry'));
      expect(emptyActionPressed, isTrue);
    });
  });
}
