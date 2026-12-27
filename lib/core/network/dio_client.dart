import 'package:dio/dio.dart';

import '../../features/auth/data/models/auth_requests.dart';
import '../../features/auth/data/models/auth_tokens.dart';
import '../../shared/services/session_event_bus.dart';
import '../config/app_config.dart';
import '../constants/api_endpoints.dart';
import '../errors/app_exception.dart';
import '../security/token_manager.dart';
import 'auth_interceptor.dart';
import 'error_interceptor.dart';

/// Centralized Dio HTTP client for AccessBridge.
///
/// Uses a dedicated auxiliary Dio client for token refresh calls so refresh
/// requests cannot recursively deadlock inside [AuthInterceptor].
class DioClient {
  DioClient({
    required AppConfig config,
    required TokenManager tokenManager,
    required SessionEventBus sessionEventBus,
    Dio? dio,
    Dio? auxiliaryDio,
    TokenRefreshCallback? customRefreshCallback,
  }) : _config = config {
    final baseOptions = BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: config.connectTimeout,
      receiveTimeout: config.receiveTimeout,
      sendTimeout: config.sendTimeout,
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      headers: const <String, dynamic>{
        'Accept': 'application/json',
      },
    );

    _auxiliaryDio = auxiliaryDio ?? Dio(baseOptions);
    _dio = dio ?? Dio(baseOptions);

    if (dio != null) {
      _dio.options = _dio.options.copyWith(
        baseUrl: config.apiBaseUrl,
        connectTimeout: config.connectTimeout,
        receiveTimeout: config.receiveTimeout,
        sendTimeout: config.sendTimeout,
        contentType: Headers.jsonContentType,
        responseType: ResponseType.json,
      );
    }

    final refreshHandler =
        customRefreshCallback ?? _defaultRefreshTokenCallback;

    _dio.interceptors.addAll(<Interceptor>[
      AuthInterceptor(
        tokenManager: tokenManager,
        retryDio: _auxiliaryDio,
        sessionEventBus: sessionEventBus,
        refreshTokenCallback: refreshHandler,
        supportsTokenRefresh: config.supportsTokenRefresh,
      ),
      ErrorInterceptor(
        sessionEventBus: sessionEventBus,
        enableLogging: config.enableNetworkLogging,
      ),
    ]);
  }

  final AppConfig _config;
  late final Dio _dio;
  late final Dio _auxiliaryDio;

  Dio get dio => _dio;

  AppConfig get config => _config;

  Future<AuthTokens?> _defaultRefreshTokenCallback(String refreshToken) async {
    if (!_config.isConfigured) {
      throw const ConfigurationException(
        message: 'API_BASE_URL is not configured.',
      );
    }

    final response = await _auxiliaryDio.post<dynamic>(
      ApiEndpoints.refreshToken,
      data: RefreshTokenRequest(refreshToken: refreshToken).toJson(),
      options: Options(
        extra: const <String, dynamic>{
          AuthInterceptor.skipAuthKey: true,
          AuthInterceptor.skipAuthRefreshKey: true,
        },
      ),
    );

    final body = response.data;
    if (body is! Map<String, dynamic>) {
      return null;
    }

    final parsed = AuthTokens.fromJson(body);
    return parsed.hasRefreshToken
        ? parsed
        : parsed.copyWith(refreshToken: refreshToken);
  }
}
