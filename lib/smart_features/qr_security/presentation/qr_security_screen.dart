import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/contracts/smart_exceptions.dart';
import '../../core/contracts/smart_permissions.dart';
import '../../core/contracts/smart_providers.dart';
import '../models/qr_models.dart';
import 'qr_matrix_widget.dart';

/// Builder hook allowing widget tests to inject a lightweight test viewfinder
/// while Android devices render the real [MobileScanner] camera feed.
typedef QrScannerViewBuilder = Widget Function(
  BuildContext context,
  void Function(String rawValue) onCodeDetected,
);

/// Secure QR Scanning & Display screen.
///
/// Enforces:
/// - Explicit Android camera permission handling.
/// - Backend-verified opaque tokens (handling valid, invalid, expired, revoked).
/// - Zero sensitive personal information inside QR contents.
class QrSecurityScreen extends ConsumerStatefulWidget {
  const QrSecurityScreen({
    super.key,
    this.scannerBuilder,
  });

  final QrScannerViewBuilder? scannerBuilder;

  @override
  ConsumerState<QrSecurityScreen> createState() => _QrSecurityScreenState();
}

class _QrSecurityScreenState extends ConsumerState<QrSecurityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _manualTokenController = TextEditingController();

  SmartPermissionState? _cameraPermission;
  bool _scannerActive = false;
  bool _isVerifying = false;
  bool _isIssuingToken = false;
  QrVerificationResult? _verificationResult;
  IssuedQrToken? _issuedToken;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _manualTokenController.dispose();
    super.dispose();
  }

  Future<void> _activateScanner() async {
    setState(() {
      _errorMessage = null;
      _verificationResult = null;
    });
    final repo = ref.read(qrSecurityRepositoryProvider);
    final status = await repo.ensureCameraPermission();
    if (!mounted) return;
    setState(() {
      _cameraPermission = status;
      _scannerActive = status == SmartPermissionState.granted;
    });
  }

  Future<void> _verifyRawToken(String rawValue) async {
    if (_isVerifying) return;
    setState(() {
      _isVerifying = true;
      _scannerActive = false;
      _errorMessage = null;
    });
    try {
      final repo = ref.read(qrSecurityRepositoryProvider);
      final result = await repo.verifyScannedContent(rawValue);
      if (!mounted) return;
      setState(() => _verificationResult = result);
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _issueNewDisplayToken() async {
    setState(() {
      _isIssuingToken = true;
      _errorMessage = null;
    });
    try {
      final repo = ref.read(qrSecurityRepositoryProvider);
      final token = await repo.fetchDisplayToken();
      if (!mounted) return;
      setState(() => _issuedToken = token);
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isIssuingToken = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Secure QR Verification'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.qr_code_scanner), text: 'Scan & Verify'),
            Tab(icon: Icon(Icons.qr_code_2), text: 'Display Pass QR'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildScanTab(theme),
          _buildDisplayTab(theme),
        ],
      ),
    );
  }

  Widget _buildScanTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'QR codes hold short-lived opaque tokens only — zero sensitive personal information. '
                'Every scan is verified online with the AccessBridge backend.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_scannerActive)
            SizedBox(
              height: 240,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: widget.scannerBuilder != null
                    ? widget.scannerBuilder!(context, _verifyRawToken)
                    : MobileScanner(
                        onDetect: (capture) {
                          for (final barcode in capture.barcodes) {
                            final raw = barcode.rawValue;
                            if (raw != null && raw.trim().isNotEmpty) {
                              _verifyRawToken(raw);
                              break;
                            }
                          }
                        },
                      ),
              ),
            )
          else
            FilledButton.icon(
              key: const Key('qr_start_camera_button'),
              onPressed: _isVerifying ? null : _activateScanner,
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Enable Camera & Scan QR'),
            ),
          if (_cameraPermission != null &&
              _cameraPermission != SmartPermissionState.granted) ...[
            const SizedBox(height: 12),
            Card(
              key: const Key('qr_permission_denied_card'),
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _cameraPermission ==
                              SmartPermissionState.permanentlyDenied
                          ? 'Camera permission is permanently denied. Open Android settings to allow QR scanning.'
                          : 'Camera permission was denied. Grant access to scan beneficiary pass QR codes.',
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _activateScanner,
                          child: const Text('Retry Permission'),
                        ),
                        if (_cameraPermission ==
                            SmartPermissionState.permanentlyDenied)
                          FilledButton(
                            onPressed: () => ref
                                .read(smartPermissionGatewayProvider)
                                .openDeviceSettings(),
                            child: const Text('Open Settings'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const Key('qr_manual_token_input'),
            controller: _manualTokenController,
            decoration: const InputDecoration(
              labelText: 'Manual Opaque Token Verification',
              hintText: 'abqr_v1.xxxxxxxxxxxx',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('qr_verify_manual_button'),
            onPressed: _isVerifying
                ? null
                : () => _verifyRawToken(_manualTokenController.text),
            icon: const Icon(Icons.verified_outlined),
            label: Text(_isVerifying ? 'Verifying...' : 'Verify Token'),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _errorMessage!,
                  key: const Key('qr_error_banner'),
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
          ],
          if (_verificationResult != null) ...[
            const SizedBox(height: 14),
            _buildVerificationResultCard(theme, _verificationResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildVerificationResultCard(
    ThemeData theme,
    QrVerificationResult result,
  ) {
    final Color accent;
    final IconData icon;
    switch (result.status) {
      case QrVerificationStatus.valid:
        accent = Colors.green;
        icon = Icons.verified;
      case QrVerificationStatus.expired:
        accent = Colors.orange;
        icon = Icons.timer_off_outlined;
      case QrVerificationStatus.revoked:
      case QrVerificationStatus.invalid:
      case QrVerificationStatus.rejectedUnsafePayload:
        accent = Colors.red;
        icon = Icons.gpp_bad_outlined;
    }

    return Card(
      key: const Key('qr_verification_result_card'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accent),
                const SizedBox(width: 8),
                Text(
                  result.status.wireValue.toUpperCase(),
                  style: theme.textTheme.titleMedium?.copyWith(color: accent),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(result.message),
            if (result.entitlementReference != null)
              Text('Reference: ${result.entitlementReference}'),
            if (result.servicePointName != null)
              Text('Service Point: ${result.servicePointName}'),
            if (result.expiresAt != null)
              Text('Expires: ${result.expiresAt!.toIso8601String()}'),
          ],
        ),
      ),
    );
  }

  Widget _buildDisplayTab(ThemeData theme) {
    final token = _issuedToken;
    final isExpired = token != null && token.isExpiredAt(DateTime.now().toUtc());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'Generate a short-lived opaque verification QR pass from the AccessBridge backend. '
            'No names, phone numbers, or national IDs are embedded inside the QR.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('qr_issue_token_button'),
            onPressed: _isIssuingToken ? null : _issueNewDisplayToken,
            icon: const Icon(Icons.refresh),
            label: Text(
              _isIssuingToken ? 'Requesting Token...' : 'Request Secure QR Token',
            ),
          ),
          const SizedBox(height: 20),
          if (token != null) ...[
            if (isExpired)
              Card(
                color: Colors.orange.withValues(alpha: 0.16),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'This QR token has expired. Request a fresh token before presenting it.',
                  ),
                ),
              )
            else
              SecureQrMatrixWidget(opaqueToken: token.token),
            const SizedBox(height: 12),
            if (token.referenceCode != null)
              Text(
                'Pass Reference: ${token.referenceCode}',
                style: theme.textTheme.titleSmall,
              ),
            Text(
              'Valid Until (UTC): ${token.expiresAt.toIso8601String()}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
