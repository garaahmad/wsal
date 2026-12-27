import '../../../../core/errors/app_exception.dart';
import '../../../../core/security/token_manager.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../models/auth_requests.dart';
import '../models/auth_session.dart';
import '../models/auth_tokens.dart';

/// Concrete [AuthRepository] coordinating remote API auth, encrypted token
/// persistence, and authoritative backend session verification.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required this._remoteDataSource,
    required this._tokenManager,
    this.supportsTokenRefresh = true,
  });

  final AuthRemoteDataSource _remoteDataSource;
  final TokenManager _tokenManager;
  final bool supportsTokenRefresh;

  @override
  Future<AuthSession> login(LoginRequest request) async {
    final session = await _remoteDataSource.login(request);
    await _persistSession(session);
    return session;
  }

  @override
  Future<AuthSession> register(RegisterRequest request) async {
    final session = await _remoteDataSource.register(request);
    await _persistSession(session);
    return session;
  }

  @override
  Future<void> logout() async {
    final refreshToken = await _tokenManager.readRefreshToken();
    try {
      await _remoteDataSource.logout(refreshToken: refreshToken);
    } catch (_) {
      // Always clear local credentials even when offline or backend rejects.
    } finally {
      await _tokenManager.clearSession();
    }
  }

  @override
  Future<AuthSession?> restoreSession() async {
    var tokens = await _tokenManager.readTokens();
    if (tokens == null) {
      return null;
    }

    if (tokens.isExpired()) {
      final refreshed = await refreshSession();
      if (refreshed == null) {
        await _tokenManager.clearSession();
        return null;
      }
      tokens = refreshed;
    }

    final cachedUser = await _tokenManager.readCachedUser();

    try {
      // Hydrate authoritative role and profile from backend rather than trusting
      // cached client role state alone.
      final freshUser = await _remoteDataSource.fetchCurrentUser();
      final latestTokens = await _tokenManager.readTokens() ?? tokens;
      final session = AuthSession(user: freshUser, tokens: latestTokens);
      await _tokenManager.saveCachedUser(freshUser);
      return session;
    } on UnauthorizedException {
      await _tokenManager.clearSession();
      return null;
    } on ForbiddenException {
      await _tokenManager.clearSession();
      return null;
    } on NetworkException {
      // Allow offline session restoration using non-expired encrypted tokens;
      // backend still enforces authorization on all subsequent API requests.
      if (cachedUser != null && !tokens.isExpired()) {
        return AuthSession(user: cachedUser, tokens: tokens);
      }
      return null;
    } catch (_) {
      if (cachedUser != null && !tokens.isExpired()) {
        return AuthSession(user: cachedUser, tokens: tokens);
      }
      return null;
    }
  }

  @override
  Future<AuthTokens?> refreshSession() async {
    if (!supportsTokenRefresh) {
      return null;
    }

    final refreshToken = await _tokenManager.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final tokens = await _remoteDataSource.refreshToken(
        RefreshTokenRequest(refreshToken: refreshToken),
      );
      await _tokenManager.saveTokens(tokens);
      return tokens;
    } on UnauthorizedException {
      await _tokenManager.clearSession();
      return null;
    } on ForbiddenException {
      await _tokenManager.clearSession();
      return null;
    }
  }

  Future<void> _persistSession(AuthSession session) async {
    await _tokenManager.saveTokens(session.tokens);
    await _tokenManager.saveCachedUser(session.user);
  }
}
