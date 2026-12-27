/// Typed exception hierarchy for AccessBridge smart & offline modules.
///
/// Maps cleanly onto Core Flutter's `AppException` and HTTP semantics so
/// offline sync, AI, OCR, and QR flows react deterministically to failures.
sealed class SmartFeatureException implements Exception {
  const SmartFeatureException({
    required this.message,
    this.code,
    this.statusCode,
    this.cause,
  });

  final String message;
  final String? code;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType(code: $code, statusCode: $statusCode, message: $message)';
}

/// Device is offline, DNS failed, socket closed, or request timed out.
final class SmartNetworkException extends SmartFeatureException {
  const SmartNetworkException({
    required super.message,
    this.isTimeout = false,
    super.code = 'network_error',
    super.statusCode,
    super.cause,
  });

  final bool isTimeout;
}

/// Backend rejected credentials or token expired (401/403).
final class SmartAuthException extends SmartFeatureException {
  const SmartAuthException({
    required super.message,
    super.code = 'unauthorized',
    super.statusCode = 401,
    super.cause,
  });
}

/// Backend returned HTTP 409 conflict (version mismatch or server-side edit).
///
/// Carries optional [serverSnapshot] so the sync engine NEVER silently
/// overwrites server data.
final class SmartConflictException extends SmartFeatureException {
  const SmartConflictException({
    required super.message,
    this.serverSnapshot,
    this.serverVersion,
    this.duplicateWarnings = const <Map<String, dynamic>>[],
    super.code = 'conflict',
    super.statusCode = 409,
    super.cause,
  });

  final Map<String, dynamic>? serverSnapshot;
  final String? serverVersion;
  final List<Map<String, dynamic>> duplicateWarnings;
}

/// Backend returned 400 / 422 validation error.
final class SmartValidationException extends SmartFeatureException {
  const SmartValidationException({
    required super.message,
    this.fieldErrors = const <String, List<String>>{},
    super.code = 'validation_error',
    super.statusCode = 422,
    super.cause,
  });

  final Map<String, List<String>> fieldErrors;
}

/// Backend AI or OCR service is unavailable, rate-limited, or errored (502/503/504/429).
final class SmartServiceUnavailableException extends SmartFeatureException {
  const SmartServiceUnavailableException({
    required super.message,
    super.code = 'service_unavailable',
    super.statusCode = 503,
    super.cause,
  });
}

/// Backend returned malformed, unexpected, or schema-invalid JSON payload.
final class SmartInvalidResponseException extends SmartFeatureException {
  const SmartInvalidResponseException({
    required super.message,
    super.code = 'invalid_response',
    super.statusCode,
    super.cause,
  });
}

/// Required Android permission (camera, media/storage) was denied or permanently denied.
final class SmartPermissionException extends SmartFeatureException {
  const SmartPermissionException({
    required super.message,
    this.isPermanentlyDenied = false,
    super.code = 'permission_denied',
    super.cause,
  });

  final bool isPermanentlyDenied;
}

/// Client-side security guard violation (e.g. attempted PII embedding inside QR).
final class SmartSecurityPolicyException extends SmartFeatureException {
  const SmartSecurityPolicyException({
    required super.message,
    super.code = 'security_policy_violation',
    super.cause,
  });
}
