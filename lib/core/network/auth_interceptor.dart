import 'dart:async';

import 'package:dio/dio.dart';

import '../../features/auth/data/models/auth_tokens.dart';
import '../../shared/services/session_event_bus.dart';
import '../errors/app_exception.dart';
import '../security/token_manager.dart';

/// Callback that exchanges a refresh token for fresh [AuthTokens].
typedef TokenRefreshCallback = Future<AuthTokens?> Function(String refreshToken);

/// Queued Dio interceptor that:
/// 1. Attaches `Authorization: Bearer <token>` on authenticated requests.
/// 2. Intercepts HTTP 401 responses and performs single-flight access token refresh
///    when supported by the backend.
/// 3. Retries the original request once with the refreshed token.
/// 4. Clears local session and emits [SessionExpiredEvent] if refresh fails.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this._tokenManager,
    required this._retryDio,
    required this._sessionEventBus,
    required this._refreshTokenCallback,
    this.supportsTokenRefresh = true,
  });

  /// Set `extra[skipAuthKey] = true` for public endpoints (login, register).
  static const String skipAuthKey = 'skipAuth';

  /// Set `extra[skipAuthRefreshKey] = true` to prevent recursive 401 refresh loops.
  static const String skipAuthRefreshKey = 'skipAuthRefresh';

  final TokenManager _tokenManager;
  final Dio _retryDio;
  final SessionEventBus _sessionEventBus;
  final TokenRefreshCallback _refreshTokenCallback;
  final bool supportsTokenRefresh;

  Future<AuthTokens?>? _inFlightRefresh;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final skipAuth = options.extra[skipAuthKey] == true;
    if (!skipAuth) {
      final tokens = await _tokenManager.readTokens();
      if (tokens != null && tokens.accessToken.isNotEmpty) {
        options.headers['Authorization'] = tokens.authorizationHeader;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final options = err.requestOptions;
    final skipAuth = options.extra[skipAuthKey] == true;
    final skipRefresh = options.extra[skipAuthRefreshKey] == true;

    if (statusCode != 401 || skipAuth || skipRefresh) {
      handler.next(err);
      return;
    }

    if (!supportsTokenRefresh) {
      await _handleExpiredSession(err, handler);
      return;
    }

    final currentTokens = await _tokenManager.readTokens();
    final sentHeader = options.headers['Authorization']?.toString();

    // If a sibling queued request already refreshed the token, retry immediately.
    if (currentTokens != null &&
        sentHeader != null &&
        currentTokens.authorizationHeader != sentHeader) {
      await _retryWithTokens(options, currentTokens, err, handler);
      return;
    }

    if (currentTokens == null || !currentTokens.hasRefreshToken) {
      await _handleExpiredSession(err, handler);
      return;
    }

    try {
      final refreshedTokens = await _runSingleFlightRefresh(
        currentTokens.refreshToken!,
      );
      if (refreshedTokens == null) {
        await _handleExpiredSession(err, handler);
        return;
      }

      await _tokenManager.saveTokens(refreshedTokens);
      await _retryWithTokens(options, refreshedTokens, err, handler);
    } catch (_) {
      await _handleExpiredSession(err, handler);
    }
  }

  Future<AuthTokens?> _runSingleFlightRefresh(String refreshToken) async {
    if (_inFlightRefresh != null) {
      return _inFlightRefresh!;
    }
    final future = _refreshTokenCallback(refreshToken);
    _inFlightRefresh = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    }
  }

  Future<void> _retryWithTokens(
    RequestOptions failedOptions,
    AuthTokens tokens,
    DioException originalError,
    ErrorInterceptorHandler handler,
  ) async {
    final retryHeaders = Map<String, dynamic>.from(failedOptions.headers)
      ..['Authorization'] = tokens.authorizationHeader;
    final retryExtra = Map<String, dynamic>.from(failedOptions.extra)
      ..[skipAuthRefreshKey] = true;

    final retryOptions = failedOptions.copyWith(
      headers: retryHeaders,
      extra: retryExtra,
    );

    try {
      final response = await _retryDio.fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } on DioException catch (retryError) {
      if (retryError.response?.statusCode == 401) {
        await _handleExpiredSession(retryError, handler);
      } else {
        handler.next(retryError);
      }
    } catch (_) {
      handler.next(originalError);
    }
  }

  Future<void> _handleExpiredSession(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    await _tokenManager.clearSession();
    _sessionEventBus.emit(
      const SessionExpiredEvent(
        reason: 'Your session has expired. Please sign in again.',
      ),
    );
    handler.next(
      err.copyWith(
        error: const UnauthorizedException(
          message: 'Your session has expired. Please sign in again.',
          isSessionExpired: true,
        ),
      ),
    );
  }
}
