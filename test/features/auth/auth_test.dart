import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/core/errors/app_exception.dart';
import 'package:wsal/core/localization/app_localizations.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:wsal/features/auth/data/models/auth_requests.dart';
import 'package:wsal/features/auth/data/models/auth_session.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:wsal/features/auth/domain/repositories/auth_repository.dart';
import 'package:wsal/features/auth/presentation/providers/auth_controller.dart';
import 'package:wsal/features/auth/presentation/utils/auth_validators.dart';
import 'package:wsal/shared/models/user_model.dart';
import 'package:wsal/shared/models/user_role.dart';
import 'package:wsal/shared/providers/app_providers.dart';
import 'package:wsal/shared/services/session_event_bus.dart';

class _MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const LoginRequest(email: 'a@b.com', password: 'x'));
    registerFallbackValue(
      const RegisterRequest(
        fullName: 'Test',
        email: 'a@b.com',
        password: 'Password1',
        requestedRole: UserRole.beneficiary,
      ),
    );
    registerFallbackValue(const RefreshTokenRequest(refreshToken: 'ref'));
  });

  const sampleUser = UserModel(
    id: 'usr-1',
    fullName: 'Nadia Hassan',
    email: 'nadia@accessbridge.org',
    role: UserRole.shelterManager,
    shelterName: 'Al-Amal Shelter',
    isVerified: true,
  );

  final sampleTokens = AuthTokens(
    accessToken: 'access-123',
    refreshToken: 'refresh-456',
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
  );

  final sampleSession = AuthSession(user: sampleUser, tokens: sampleTokens);

  group('AuthValidators', () {
    const en = AppLocalizations(Locale('en'));
    const ar = AppLocalizations(Locale('ar'));

    test('validates emails accurately in EN and AR', () {
      expect(AuthValidators.validateEmail('', en), en.validationEmailRequired);
      expect(AuthValidators.validateEmail('bad-email', ar), ar.validationEmailInvalid);
      expect(AuthValidators.validateEmail('user@example.org', en), isNull);
    });

    test('enforces registration password strength and match', () {
      expect(
        AuthValidators.validateRegistrationPassword('short', en),
        en.validationPasswordTooShort,
      );
      expect(
        AuthValidators.validateRegistrationPassword('lowercase1', en),
        en.validationPasswordComplexity,
      );
      expect(
        AuthValidators.validateRegistrationPassword('SecurePass1', en),
        isNull,
      );
      expect(
        AuthValidators.validateConfirmPassword('Mismatch1', 'SecurePass1', en),
        en.validationPasswordsDoNotMatch,
      );
      expect(
        AuthValidators.validateConfirmPassword('SecurePass1', 'SecurePass1', en),
        isNull,
      );
    });

    test('validates full name and optional phone', () {
      expect(AuthValidators.validateFullName(' ', en), en.validationFullNameRequired);
      expect(AuthValidators.validateFullName('A', en), en.validationFullNameTooShort);
      expect(AuthValidators.validateFullName('Amina', en), isNull);
      expect(AuthValidators.validateOptionalPhone('', en), isNull);
      expect(AuthValidators.validateOptionalPhone('abc', en), en.validationPhoneInvalid);
      expect(AuthValidators.validateOptionalPhone('+970 59 123 4567', en), isNull);
    });
  });

  group('AuthRepositoryImpl', () {
    late _MockAuthRemoteDataSource remote;
    late InMemorySecureStorageService secureStorage;
    late TokenManager tokenManager;
    late AuthRepositoryImpl repository;

    setUp(() {
      remote = _MockAuthRemoteDataSource();
      secureStorage = InMemorySecureStorageService();
      tokenManager = TokenManager(secureStorage);
      repository = AuthRepositoryImpl(
        remoteDataSource: remote,
        tokenManager: tokenManager,
      );
    });

    test('login persists tokens and user to encrypted storage', () async {
      when(() => remote.login(any())).thenAnswer((_) async => sampleSession);

      final result = await repository.login(
        const LoginRequest(
          email: 'nadia@accessbridge.org',
          password: 'Password1',
        ),
      );

      expect(result, sampleSession);
      expect((await tokenManager.readTokens())?.accessToken, 'access-123');
      expect(await tokenManager.readCachedUser(), sampleUser);
    });

    test('RegisterRequest never submits super_admin as self-registered role', () {
      const request = RegisterRequest(
        fullName: 'Attempted Admin',
        email: 'attempt@example.org',
        password: 'Password1',
        requestedRole: UserRole.superAdmin,
      );

      expect(request.toJson()['requested_role'], UserRole.beneficiary.wireValue);
    });

    test('logout clears local tokens even if backend call fails offline', () async {
      await tokenManager.saveTokens(sampleTokens);
      await tokenManager.saveCachedUser(sampleUser);

      when(
        () => remote.logout(refreshToken: any(named: 'refreshToken')),
      ).thenThrow(const NetworkException(message: 'Offline'));

      await repository.logout();

      expect(await tokenManager.readTokens(), isNull);
      expect(await tokenManager.readCachedUser(), isNull);
    });

    test('restoreSession refreshes authoritative role from backend /auth/me', () async {
      await tokenManager.saveTokens(sampleTokens);
      // Stale cached role says beneficiary, backend says fieldWorker.
      await tokenManager.saveCachedUser(
        sampleUser.copyWith(role: UserRole.beneficiary),
      );

      final authoritativeUser = sampleUser.copyWith(role: UserRole.fieldWorker);
      when(() => remote.fetchCurrentUser())
          .thenAnswer((_) async => authoritativeUser);

      final restored = await repository.restoreSession();

      expect(restored?.user.role, UserRole.fieldWorker);
      expect((await tokenManager.readCachedUser())?.role, UserRole.fieldWorker);
    });

    test('restoreSession refreshes expired access token before hydrating user', () async {
      final expiredTokens = AuthTokens(
        accessToken: 'stale-access',
        refreshToken: 'valid-refresh',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );
      final refreshedTokens = AuthTokens(
        accessToken: 'new-access',
        refreshToken: 'new-refresh',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );
      await tokenManager.saveTokens(expiredTokens);
      await tokenManager.saveCachedUser(sampleUser);

      when(() => remote.refreshToken(any()))
          .thenAnswer((_) async => refreshedTokens);
      when(() => remote.fetchCurrentUser()).thenAnswer((_) async => sampleUser);

      final restored = await repository.restoreSession();

      expect(restored?.tokens.accessToken, 'new-access');
      expect(restored?.user, sampleUser);
    });

    test('restoreSession clears credentials when backend returns 401', () async {
      await tokenManager.saveTokens(sampleTokens);
      await tokenManager.saveCachedUser(sampleUser);

      when(() => remote.fetchCurrentUser()).thenThrow(
        const UnauthorizedException(message: 'Token revoked'),
      );

      final restored = await repository.restoreSession();

      expect(restored, isNull);
      expect(await tokenManager.readTokens(), isNull);
    });

    test('restoreSession allows cached non-expired session when offline', () async {
      await tokenManager.saveTokens(sampleTokens);
      await tokenManager.saveCachedUser(sampleUser);

      when(() => remote.fetchCurrentUser()).thenThrow(
        const NetworkException(message: 'No internet'),
      );

      final restored = await repository.restoreSession();

      expect(restored?.user, sampleUser);
      expect(restored?.tokens.accessToken, 'access-123');
    });
  });

  group('AuthController', () {
    late _MockAuthRepository repository;
    late SessionEventBus eventBus;
    late ProviderContainer container;

    setUp(() {
      repository = _MockAuthRepository();
      eventBus = SessionEventBus();
      container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          sessionEventBusProvider.overrideWithValue(eventBus),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await eventBus.dispose();
    });

    test('transitions through bootstrap, login, error, and logout cleanly', () async {
      when(() => repository.restoreSession()).thenAnswer((_) async => null);
      when(() => repository.login(any())).thenAnswer((_) async => sampleSession);
      when(() => repository.logout()).thenAnswer((_) async {});

      final notifier = container.read(authControllerProvider.notifier);

      expect(container.read(authControllerProvider).status, AuthStatus.initial);
      await notifier.bootstrapSession();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );

      final ok = await notifier.login(
        email: 'nadia@accessbridge.org',
        password: 'Password1',
      );
      expect(ok, isTrue);
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      expect(container.read(authControllerProvider).role, UserRole.shelterManager);

      await notifier.logout();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      expect(container.read(authControllerProvider).user, isNull);
    });

    test('surfaces authentication failure messages', () async {
      when(() => repository.login(any())).thenThrow(
        const UnauthorizedException(message: 'Invalid email or password.'),
      );

      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'wrong@accessbridge.org',
            password: 'bad',
          );

      expect(ok, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isFalse);
      expect(state.errorMessage, 'Invalid email or password.');
    });

    test('reacts to SessionExpiredEvent by clearing authenticated state', () async {
      when(() => repository.login(any())).thenAnswer((_) async => sampleSession);

      await container.read(authControllerProvider.notifier).login(
            email: 'nadia@accessbridge.org',
            password: 'Password1',
          );
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);

      eventBus.emit(const SessionExpiredEvent(reason: 'Token expired'));
      await Future<void>.delayed(Duration.zero);

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.sessionExpired, isTrue);
      expect(state.user, isNull);
    });
  });
}
