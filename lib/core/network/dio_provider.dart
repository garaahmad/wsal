import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

/// Shared AppConfig provider — overrideable in tests or by Core Agent bootstrap.
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

/// Optional bearer token provider supplied by Core Auth layer.
final authBearerTokenProvider = Provider<String?>((ref) => null);

/// Shared Dio HTTP client provider.
///
/// When merged with the Core Agent's `DioClient`, simply override this provider
/// with `dioClient.dio` — all feature repositories consume this single [Dio] instance.
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: config.connectTimeout,
      receiveTimeout: config.receiveTimeout,
      sendTimeout: config.sendTimeout,
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      headers: const <String, dynamic>{
        'Accept': 'application/json',
      },
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        // Never attach auth headers to strictly anonymous endpoints (e.g. confidential complaints).
        final skipAuth = options.extra['skipAuth'] == true;
        if (!skipAuth) {
          final token = ref.read(authBearerTokenProvider);
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
        }
        handler.next(options);
      },
    ),
  );

  return dio;
});
