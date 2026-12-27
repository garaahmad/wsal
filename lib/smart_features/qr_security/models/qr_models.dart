import '../../core/contracts/smart_exceptions.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/json_parsing.dart';

/// Backend verification outcome for a scanned AccessBridge QR token.
enum QrVerificationStatus {
  valid('valid'),
  invalid('invalid'),
  expired('expired'),
  revoked('revoked'),
  rejectedUnsafePayload('rejected_unsafe_payload');

  const QrVerificationStatus(this.wireValue);
  final String wireValue;

  static QrVerificationStatus fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'valid' || 'ok' || 'verified' => QrVerificationStatus.valid,
      'expired' => QrVerificationStatus.expired,
      'revoked' || 'cancelled' => QrVerificationStatus.revoked,
      _ => QrVerificationStatus.invalid,
    };
  }
}

/// Validates that QR contents contain ONLY an opaque verification token
/// and NEVER embed sensitive personal information (PII).
abstract final class QrTokenPolicy {
  /// Accepts opaque AccessBridge tokens (`abqr_v1.<token>` or base64url/hex-safe strings).
  static final RegExp _opaqueTokenRegex = RegExp(
    r'^(?:abqr_v\d+\.)?[A-Za-z0-9_\-\.]{12,256}$',
  );

  /// Validates [rawContent] and throws [SmartSecurityPolicyException] if it
  /// contains sensitive PII or fails opaque token formatting rules.
  static String assertSafeOpaqueToken(String rawContent) {
    final trimmed = rawContent.trim();
    if (trimmed.isEmpty) {
      throw const SmartValidationException(
        message: 'QR token cannot be empty.',
      );
    }
    if (ArabicTextUtils.containsSensitivePii(trimmed) ||
        ArabicTextUtils.containsArabic(trimmed) ||
        trimmed.contains('{') ||
        trimmed.contains(' ') ||
        trimmed.contains('\n')) {
      throw const SmartSecurityPolicyException(
        message:
            'QR code rejected: QR payloads must contain only an opaque token with zero personal information.',
      );
    }
    if (!_opaqueTokenRegex.hasMatch(trimmed)) {
      throw const SmartValidationException(
        message: 'Invalid QR token format.',
      );
    }
    return trimmed;
  }

  /// Non-throwing helper for UI guards.
  static bool isSafeOpaqueToken(String rawContent) {
    try {
      assertSafeOpaqueToken(rawContent);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Short-lived opaque QR token issued by the backend for display on screen.
class IssuedQrToken {
  const IssuedQrToken({
    required this.token,
    required this.expiresAt,
    required this.purpose,
    this.referenceCode,
  });

  final String token;
  final DateTime expiresAt;
  final String purpose;
  final String? referenceCode;

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  factory IssuedQrToken.fromBackendJson(Map<String, dynamic> json) {
    final container = json['data'] is Map
        ? SmartJson.asMap(json['data'], context: 'issued_qr_token')
        : json;

    final rawToken = SmartJson.requireString(
      container,
      'token',
      aliases: const ['qr_token', 'opaque_token'],
      context: 'issued_qr_token',
    );
    final safeToken = QrTokenPolicy.assertSafeOpaqueToken(rawToken);
    final expiresAt = SmartJson.optionalDateTime(
      container,
      'expires_at',
      aliases: const ['expiry', 'valid_until'],
    );
    if (expiresAt == null) {
      throw const SmartInvalidResponseException(
        message: 'Issued QR token is missing a valid expires_at timestamp.',
      );
    }
    return IssuedQrToken(
      token: safeToken,
      expiresAt: expiresAt.toUtc(),
      purpose:
          SmartJson.optionalString(container, 'purpose') ??
          'aid_distribution_checkin',
      referenceCode: SmartJson.optionalString(
        container,
        'reference_code',
        aliases: const ['short_code'],
      ),
    );
  }
}

/// Authenticated backend verification result for a scanned QR token.
class QrVerificationResult {
  const QrVerificationResult({
    required this.status,
    required this.message,
    this.verificationId,
    this.entitlementReference,
    this.servicePointName,
    this.expiresAt,
    this.verifiedAt,
  });

  final QrVerificationStatus status;
  final String message;
  final String? verificationId;
  final String? entitlementReference;
  final String? servicePointName;
  final DateTime? expiresAt;
  final DateTime? verifiedAt;

  bool get isValid => status == QrVerificationStatus.valid;

  factory QrVerificationResult.fromBackendJson(
    Map<String, dynamic> json, {
    required DateTime now,
  }) {
    final container = json['data'] is Map
        ? SmartJson.asMap(json['data'], context: 'qr_verification')
        : json;

    final rawStatus = SmartJson.optionalString(
      container,
      'status',
      aliases: const ['verification_status'],
    );
    final boolValid = SmartJson.optionalBool(container, 'valid');
    final expiresAt = SmartJson.optionalDateTime(container, 'expires_at');

    var status = rawStatus != null
        ? QrVerificationStatus.fromWireValue(rawStatus)
        : (boolValid
              ? QrVerificationStatus.valid
              : QrVerificationStatus.invalid);

    // Defensive client expiry check in addition to server expiry enforcement.
    if (status == QrVerificationStatus.valid &&
        expiresAt != null &&
        !now.toUtc().isBefore(expiresAt.toUtc())) {
      status = QrVerificationStatus.expired;
    }

    final defaultMessage = switch (status) {
      QrVerificationStatus.valid => 'QR token verified by backend.',
      QrVerificationStatus.expired =>
        'QR token has expired. Request a newly issued token.',
      QrVerificationStatus.revoked => 'QR token has been revoked.',
      QrVerificationStatus.rejectedUnsafePayload =>
        'QR payload rejected due to PII security policy.',
      QrVerificationStatus.invalid => 'QR token is invalid or unrecognized.',
    };

    return QrVerificationResult(
      status: status,
      message:
          SmartJson.optionalString(container, 'message', aliases: const ['reason']) ??
          defaultMessage,
      verificationId: SmartJson.optionalString(
        container,
        'verification_id',
        aliases: const ['id'],
      ),
      entitlementReference: SmartJson.optionalString(
        container,
        'entitlement_reference',
        aliases: const ['reference_code', 'pass_reference'],
      ),
      servicePointName: SmartJson.optionalString(
        container,
        'service_point_name',
        aliases: const ['location_name'],
      ),
      expiresAt: expiresAt?.toUtc(),
      verifiedAt: now.toUtc(),
    );
  }
}
