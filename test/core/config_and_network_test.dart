import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wsal/core/config/app_config.dart';
import 'package:wsal/core/errors/app_exception.dart';
import 'package:wsal/core/errors/error_mapper.dart';
import 'package:wsal/core/network/auth_interceptor.dart';
import 'package:wsal/core/network/dio_client.dart';
import 'package:wsal/core/security/secure_storage_service.dart';
import 'package:wsal/core/security/token_manager.dart';
import 'package:wsal/features/auth/data/models/auth_tokens.dart';
import 'package:wsal/shared/services/session_event_bus.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _AdapterHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  group('AppConfig', () {
    test('rejects unconfigured or non-HTTPS production URLs', () {
      const missingProd = AppConfig(
        environment: AppEnvironment.production,
        apiBaseUrl: '',
      );
      expect(missingProd.isConfigured, isFalse);
      expect(missingProd.validate, throwsStateError);

      const insecureProd = AppConfig(
        environment: AppEnvironment.production,
        apiBaseUrl: 'http://api.example.org/v1',
      );
      expect(insecureProd.isConfigured, isTrue);
      expect(insecureProd.validate, throwsStateError);

      const validProd = AppConfig(
        environment: AppEnvironment.production,
        apiBaseUrl: 'https://api.example.org/v1',
      );
      expect(() => validProd.validate(), returnsNormally);
    });

    test('fromEnvironment provides local emulator fallback in development', () {
      final config = AppConfig.fromEnvironment();
      expect(config.environment, AppEnvironment.development);
      expect(config.apiBaseUrl, AppConfig.localDevFallbackBaseUrl);
      expect(config.isConfigured, isTrue);
    });
  });

  group('ErrorMapper', () {
    test('maps validation errors with field errors', () {
      final options = RequestOptions(path: '/auth/register');
      final dioErr = DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(
          requestOptions: options,
          statusCode: 422,
          data: <String, dynamic>{
            'message': 'Validation failed',
            'errors': <String, dynamic>{
              'email': <String>['Email already taken'],
            },
          },
        ),
      );

      final mapped = ErrorMapper.fromDioException(dioErr);
      expect(mapped, isA<ValidationException>());
      final validation = mapped as ValidationException;
      expect(validation.message, 'Validation failed');
      expect(validation.fieldErrors['email'], <String>['Email already taken']);
    });

    test('maps timeouts to NetworkException with isTimeout = true', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        type: DioExceptionType.receiveTimeout,
      );

      final mapped = ErrorMapper.fromDioException(dioErr);
      expect(mapped, isA<NetworkException>());
      expect((mapped as NetworkException).isTimeout, isTrue);
    });
  });

  group('DioClient & AuthInterceptor', () {
    late InMemorySecureStorageService storage;
    late TokenManager tokenManager;
    late SessionEventBus eventBus;
    const config = AppConfig(
      environment: AppEnvironment.development,
      apiBaseUrl: 'https://api.test.local/api/v1',
    );

    setUp(() {
      storage = InMemorySecureStorageService();
      tokenManager = TokenManager(storage);
      eventBus = SessionEventBus();
    });

    tearDown(() async {
      await eventBus.dispose();
    });

    test('injects Bearer token on protected calls and skips public calls', () async {
      await tokenManager.saveTokens(
        const AuthTokens(accessToken: 'abc-token'),
      );

      final capturedAuthHeaders = <String?>[];
      final dio = Dio();
      dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        capturedAuthHeaders.add(options.headers['Authorization']?.toString());
        return _jsonResponse(<String, dynamic>{'ok': true}, 200);
      });

      final client = DioClient(
        config: config,
        tokenManager: tokenManager,
        sessionEventBus: eventBus,
        dio: dio,
      );

      await client.dio.get<dynamic>('/protected');
      await client.dio.post<dynamic>(
        '/auth/login',
        options: Options(
          extra: const <String, dynamic>{AuthInterceptor.skipAuthKey: true},
        ),
      );

      expect(capturedAuthHeaders, <String?>['Bearer abc-token', null]);
    });

    test('refreshes access token on 401 and retries original request', () async {
      await tokenManager.saveTokens(
        const AuthTokens(
          accessToken: 'expired-access',
          refreshToken: 'valid-refresh',
        ),
      );

      var refreshInvocations = 0;
      final primaryDio = Dio();
      final retryDio = Dio();

      primaryDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        return _jsonResponse(<String, dynamic>{'message': 'Token expired'}, 401);
      });

      retryDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        expect(options.headers['Authorization'], 'Bearer fresh-access');
        return _jsonResponse(<String, dynamic>{'status': 'recovered'}, 200);
      });

      final client = DioClient(
        config: config,
        tokenManager: tokenManager,
        sessionEventBus: eventBus,
        dio: primaryDio,
        auxiliaryDio: retryDio,
        customRefreshCallback: (refreshToken) async {
          refreshInvocations++;
          expect(refreshToken, 'valid-refresh');
          return const AuthTokens(
            accessToken: 'fresh-access',
            refreshToken: 'fresh-refresh',
          );
        },
      );

      final response = await client.dio.get<dynamic>('/auth/me');

      expect(response.statusCode, 200);
      expect(response.data, <String, dynamic>{'status': 'recovered'});
      expect(refreshInvocations, 1);

      final stored = await tokenManager.readTokens();
      expect(stored?.accessToken, 'fresh-access');
      expect(stored?.refreshToken, 'fresh-refresh');
    });

    test('clears session and emits SessionExpiredEvent when refresh fails', () async {
      await tokenManager.saveTokens(
        const AuthTokens(
          accessToken: 'expired-access',
          refreshToken: 'revoked-refresh',
        ),
      );

      final emittedEvents = <SessionEvent>[];
      final sub = eventBus.stream.listen(emittedEvents.add);

      final primaryDio = Dio();
      primaryDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        return _jsonResponse(<String, dynamic>{'message': 'Unauthorized'}, 401);
      });

      final client = DioClient(
        config: config,
        tokenManager: tokenManager,
        sessionEventBus: eventBus,
        dio: primaryDio,
        customRefreshCallback: (_) async => null,
      );

      await expectLater(
        () => client.dio.get<dynamic>('/auth/me'),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'mapped error',
            isA<UnauthorizedException>().having(
              (u) => u.isSessionExpired,
              'isSessionExpired',
              isTrue,
            ),
          ),
        ),
      );

      await Future<void>.delayed(Duration.zero);
      expect(await tokenManager.readTokens(), isNull);
      expect(emittedEvents.whereType<SessionExpiredEvent>(), hasLength(1));

      await sub.cancel();
    });

    test('maps HTTP 403 to ForbiddenException and emits AccessForbiddenEvent', () async {
      final emittedEvents = <SessionEvent>[];
      final sub = eventBus.stream.listen(emittedEvents.add);

      final primaryDio = Dio();
      primaryDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        return _jsonResponse(<String, dynamic>{'message': 'Forbidden role'}, 403);
      });

      final client = DioClient(
        config: config,
        tokenManager: tokenManager,
        sessionEventBus: eventBus,
        dio: primaryDio,
      );

      await expectLater(
        () => client.dio.get<dynamic>('/admin/audit'),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'mapped error',
            isA<ForbiddenException>(),
          ),
        ),
      );

      await Future<void>.delayed(Duration.zero);
      expect(emittedEvents.whereType<AccessForbiddenEvent>(), hasLength(1));

      await sub.cancel();
    });
  });
}
