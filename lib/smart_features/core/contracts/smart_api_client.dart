import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';

import 'smart_exceptions.dart';

/// Descriptor for a multipart file upload (e.g., OCR image or PDF).
class SmartUploadFile {
  const SmartUploadFile({
    required this.fieldName,
    required this.fileName,
    required this.mimeType,
    this.filePath,
    this.bytes,
  }) : assert(
         filePath != null || bytes != null,
         'Either filePath or bytes must be provided for upload.',
       );

  final String fieldName;
  final String fileName;
  final String mimeType;
  final String? filePath;
  final List<int>? bytes;
}

/// Normalized HTTP response returned by [SmartApiClient].
class SmartApiResponse {
  const SmartApiResponse({
    required this.statusCode,
    required this.data,
    this.headers = const <String, String>{},
  });

  final int statusCode;
  final dynamic data;
  final Map<String, String> headers;

  Map<String, dynamic> requireJsonMap() {
    if (data is Map<String, dynamic>) {
      return data as Map<String, dynamic>;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data as Map);
    }
    throw const SmartInvalidResponseException(
      message: 'Expected a JSON object from backend API.',
    );
  }

  List<dynamic> requireJsonList({String? listKey}) {
    if (data is List) {
      return data as List<dynamic>;
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data as Map);
      final keysToTry = <String>[
        ?listKey,
        'items',
        'data',
        'results',
      ];
      for (final key in keysToTry) {
        final candidate = map[key];
        if (candidate is List) {
          return candidate;
        }
      }
    }
    throw const SmartInvalidResponseException(
      message: 'Expected a JSON list from backend API.',
    );
  }
}

/// Thin network contract consumed by all AccessBridge smart modules.
///
/// IMPORTANT: Smart modules NEVER instantiate authentication interceptors,
/// token storage, or refresh flows. Instead, they consume Core Flutter's
/// pre-configured [Dio] instance via [DioSmartApiClient].
abstract interface class SmartApiClient {
  Future<SmartApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  });

  Future<SmartApiResponse> post(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  });

  Future<SmartApiResponse> put(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  });

  Future<SmartApiResponse> patch(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  });

  Future<SmartApiResponse> postMultipart(
    String path, {
    required SmartUploadFile file,
    Map<String, String> fields = const <String, String>{},
    String? idempotencyKey,
    Map<String, String>? headers,
  });
}

/// Default adapter delegating all network traffic to Core Flutter's [Dio] instance.
class DioSmartApiClient implements SmartApiClient {
  DioSmartApiClient(this._dio);

  final Dio _dio;

  @override
  Future<SmartApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  }) {
    return _guard(
      () => _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: Options(headers: headers),
      ),
    );
  }

  @override
  Future<SmartApiResponse> post(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  }) {
    return _guard(
      () => _dio.post<dynamic>(
        path,
        data: body,
        options: Options(
          headers: _buildHeaders(
            headers: headers,
            idempotencyKey: idempotencyKey,
          ),
        ),
      ),
    );
  }

  @override
  Future<SmartApiResponse> put(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  }) {
    return _guard(
      () => _dio.put<dynamic>(
        path,
        data: body,
        options: Options(
          headers: _buildHeaders(
            headers: headers,
            idempotencyKey: idempotencyKey,
          ),
        ),
      ),
    );
  }

  @override
  Future<SmartApiResponse> patch(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  }) {
    return _guard(
      () => _dio.patch<dynamic>(
        path,
        data: body,
        options: Options(
          headers: _buildHeaders(
            headers: headers,
            idempotencyKey: idempotencyKey,
          ),
        ),
      ),
    );
  }

  @override
  Future<SmartApiResponse> postMultipart(
    String path, {
    required SmartUploadFile file,
    Map<String, String> fields = const <String, String>{},
    String? idempotencyKey,
    Map<String, String>? headers,
  }) async {
    final mediaType = _parseMediaType(file.mimeType);
    final MultipartFile multipartFile;
    if (file.bytes != null) {
      multipartFile = MultipartFile.fromBytes(
        file.bytes!,
        filename: file.fileName,
        contentType: mediaType,
      );
    } else {
      final pathOnDisk = file.filePath!;
      if (!File(pathOnDisk).existsSync()) {
        throw SmartValidationException(
          message: 'Selected file no longer exists on device: ${file.fileName}',
        );
      }
      multipartFile = await MultipartFile.fromFile(
        pathOnDisk,
        filename: file.fileName,
        contentType: mediaType,
      );
    }

    final formData = FormData.fromMap(<String, dynamic>{
      ...fields,
      file.fieldName: multipartFile,
    });

    return _guard(
      () => _dio.post<dynamic>(
        path,
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
          headers: _buildHeaders(
            headers: headers,
            idempotencyKey: idempotencyKey,
          ),
        ),
      ),
    );
  }

  Map<String, String> _buildHeaders({
    Map<String, String>? headers,
    String? idempotencyKey,
  }) {
    return <String, String>{
      ...?headers,
      if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        'Idempotency-Key': idempotencyKey.trim(),
    };
  }

  MediaType _parseMediaType(String mimeType) {
    final parts = mimeType.split('/');
    if (parts.length == 2) {
      return MediaType(parts[0].trim(), parts[1].trim());
    }
    return MediaType('application', 'octet-stream');
  }

  Future<SmartApiResponse> _guard(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final response = await call();
      final status = response.statusCode ?? 200;
      final normalizedHeaders = <String, String>{};
      response.headers.forEach((key, values) {
        if (values.isNotEmpty) {
          normalizedHeaders[key.toLowerCase()] = values.first;
        }
      });
      return SmartApiResponse(
        statusCode: status,
        data: response.data,
        headers: normalizedHeaders,
      );
    } on DioException catch (error) {
      throw mapDioException(error);
    } on SmartFeatureException {
      rethrow;
    } catch (error) {
      throw SmartInvalidResponseException(
        message: 'Unexpected client error while processing backend response.',
        cause: error,
      );
    }
  }

  /// Translates [DioException] into a deterministic [SmartFeatureException].
  static SmartFeatureException mapDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return SmartNetworkException(
          message: 'Backend request timed out. Local data has been preserved.',
          isTimeout: true,
          cause: error,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.cancel:
        return SmartNetworkException(
          message: 'Unable to reach AccessBridge backend. Check connectivity.',
          cause: error,
        );
      case DioExceptionType.badCertificate:
        return SmartSecurityPolicyException(
          message: 'TLS certificate verification failed for backend connection.',
          cause: error,
        );
      case DioExceptionType.badResponse:
        return _mapBadResponse(error);
      case DioExceptionType.unknown:
        if (error.error is SocketException) {
          return SmartNetworkException(
            message: 'No network connection available.',
            cause: error,
          );
        }
        return SmartNetworkException(
          message: error.message ?? 'Unexpected network failure.',
          cause: error,
        );
    }
  }

  static SmartFeatureException _mapBadResponse(DioException error) {
    final statusCode = error.response?.statusCode ?? 500;
    final raw = error.response?.data;
    final body = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final serverMessage =
        _extractString(body, const ['message', 'detail', 'error']) ??
        'Backend returned HTTP $statusCode.';

    if (statusCode == 401 || statusCode == 403) {
      return SmartAuthException(
        message: serverMessage,
        statusCode: statusCode,
        cause: error,
      );
    }

    if (statusCode == 409) {
      final snapshotRaw = body?['server_record'] ?? body?['server_snapshot'];
      final warningsRaw = body?['duplicate_warnings'] ?? body?['duplicates'];
      final warnings = <Map<String, dynamic>>[];
      if (warningsRaw is List) {
        for (final item in warningsRaw) {
          if (item is Map) {
            warnings.add(Map<String, dynamic>.from(item));
          }
        }
      }
      return SmartConflictException(
        message: serverMessage,
        serverSnapshot: snapshotRaw is Map
            ? Map<String, dynamic>.from(snapshotRaw)
            : null,
        serverVersion: body?['server_version']?.toString(),
        duplicateWarnings: warnings,
        cause: error,
      );
    }

    if (statusCode == 400 || statusCode == 422) {
      final errors = <String, List<String>>{};
      final rawErrors = body?['errors'] ?? body?['field_errors'];
      if (rawErrors is Map) {
        for (final entry in rawErrors.entries) {
          if (entry.value is List) {
            errors[entry.key.toString()] = (entry.value as List)
                .map((e) => e.toString())
                .toList(growable: false);
          } else if (entry.value != null) {
            errors[entry.key.toString()] = <String>[entry.value.toString()];
          }
        }
      }
      return SmartValidationException(
        message: serverMessage,
        fieldErrors: errors,
        statusCode: statusCode,
        cause: error,
      );
    }

    if (statusCode == 429 || statusCode >= 500) {
      return SmartServiceUnavailableException(
        message: serverMessage,
        statusCode: statusCode,
        cause: error,
      );
    }

    return SmartInvalidResponseException(
      message: serverMessage,
      statusCode: statusCode,
      cause: error,
    );
  }

  static String? _extractString(Map<String, dynamic>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }
}
