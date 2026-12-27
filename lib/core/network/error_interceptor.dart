import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../../shared/services/session_event_bus.dart';
import '../errors/app_exception.dart';
import '../errors/error_mapper.dart';

/// Normalizes Dio failures into [AppException], emits backend 403 events,
/// and provides redacted debug logging (never logs headers, tokens, or payloads).
class ErrorInterceptor extends Interceptor {
  ErrorInterceptor({
    required this._sessionEventBus,
    this.enableLogging = false,
  });

  final SessionEventBus _sessionEventBus;
  final bool enableLogging;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (enableLogging) {
      developer.log(
        'HTTP ${options.method} ${options.path}',
        name: 'AccessBridge.Network',
      );
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (enableLogging) {
      developer.log(
        'HTTP ${response.statusCode} ${response.requestOptions.method} '
        '${response.requestOptions.path}',
        name: 'AccessBridge.Network',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final mapped = ErrorMapper.fromDioException(err);

    if (mapped is ForbiddenException) {
      _sessionEventBus.emit(AccessForbiddenEvent(message: mapped.message));
    }

    if (enableLogging) {
      developer.log(
        'HTTP ERROR (${mapped.statusCode ?? mapped.code}) '
        '${err.requestOptions.method} ${err.requestOptions.path}',
        name: 'AccessBridge.Network',
      );
    }

    handler.next(err.copyWith(error: mapped));
  }
}
