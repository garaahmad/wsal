import '../../core/contracts/smart_api_client.dart';
import '../../core/contracts/smart_endpoints.dart';
import '../../core/contracts/smart_exceptions.dart';
import '../../core/contracts/smart_permissions.dart';
import '../models/qr_models.dart';

/// Repository handling secure opaque QR token issuance, camera permission checks,
/// and backend token verification.
class QrSecurityRepository {
  QrSecurityRepository({
    required this._apiClient,
    required this._permissionGateway,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final SmartApiClient _apiClient;
  final SmartPermissionGateway _permissionGateway;
  final DateTime Function() _clock;

  /// Requests Android camera permission before activating the QR viewfinder.
  Future<SmartPermissionState> ensureCameraPermission() async {
    final current = await _permissionGateway.checkCameraPermission();
    if (current == SmartPermissionState.granted) {
      return current;
    }
    return _permissionGateway.requestCameraPermission();
  }

  /// Requests a short-lived, PII-free opaque QR token from the backend.
  Future<IssuedQrToken> fetchDisplayToken({
    String purpose = 'aid_distribution_checkin',
  }) async {
    final response = await _apiClient.post(
      SmartEndpoints.qrIssueToken,
      body: <String, dynamic>{
        'purpose': purpose,
        'include_pii': false,
      },
    );
    final map = response.requireJsonMap();
    return IssuedQrToken.fromBackendJson(map);
  }

  /// Validates scanned QR content locally for PII/format safety and verifies
  /// it against the authenticated AccessBridge backend.
  Future<QrVerificationResult> verifyScannedContent(String rawScanned) async {
    final String safeToken;
    try {
      safeToken = QrTokenPolicy.assertSafeOpaqueToken(rawScanned);
    } on SmartSecurityPolicyException catch (policyError) {
      return QrVerificationResult(
        status: QrVerificationStatus.rejectedUnsafePayload,
        message: policyError.message,
        verifiedAt: _clock(),
      );
    } on SmartValidationException catch (validationError) {
      return QrVerificationResult(
        status: QrVerificationStatus.invalid,
        message: validationError.message,
        verifiedAt: _clock(),
      );
    }

    try {
      final response = await _apiClient.post(
        SmartEndpoints.qrVerify,
        body: <String, dynamic>{'token': safeToken},
      );
      final map = response.requireJsonMap();
      return QrVerificationResult.fromBackendJson(map, now: _clock());
    } on SmartValidationException catch (error) {
      final lower = error.message.toLowerCase();
      final status = lower.contains('expired')
          ? QrVerificationStatus.expired
          : (lower.contains('revoked')
                ? QrVerificationStatus.revoked
                : QrVerificationStatus.invalid);
      return QrVerificationResult(
        status: status,
        message: error.message,
        verifiedAt: _clock(),
      );
    }
  }
}
