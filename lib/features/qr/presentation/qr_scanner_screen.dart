import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/network/dio_provider.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';

/// Feature 12 (Part B): Scan beneficiary QR with device camera (`mobile_scanner`),
/// verify token via backend API (`POST /qr/verify`), and clearly handle valid,
/// invalid, expired, and revoked QR tokens.
class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key, this.enableCameraPreview = true});

  /// Can be disabled in headless widget tests where camera plugins are unavailable.
  final bool enableCameraPreview;

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  MobileScannerController? _scannerController;
  final _manualTokenController = TextEditingController();

  bool _verifying = false;
  bool _torchOn = false;
  QrVerificationResult? _result;
  bool _isDemoFallback = false;
  String? _lastScannedRaw;

  @override
  void initState() {
    super.initState();
    if (widget.enableCameraPreview) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _manualTokenController.dispose();
    super.dispose();
  }

  Future<void> _verifyToken(String rawToken) async {
    final trimmed = rawToken.trim();
    if (trimmed.isEmpty || _verifying) return;

    setState(() {
      _verifying = true;
      _lastScannedRaw = trimmed;
    });

    try {
      final response = await ref
          .read(accessBridgeRepositoryProvider)
          .verifyQrToken(trimmed);
      if (mounted) {
        setState(() {
          _result = response.data;
          _isDemoFallback = response.isDemoFallback;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorMapper.fromObject(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_verifying) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty && value != _lastScannedRaw) {
        _manualTokenController.text = value;
        _verifyToken(value);
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final config = ref.watch(appConfigProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Scan & Verify Beneficiary QR', 'مسح والتحقق من رمز QR')),
        actions: [
          if (_scannerController != null) ...[
            IconButton(
              tooltip: s.tr('Toggle Flash', 'الفلاش'),
              onPressed: () async {
                await _scannerController?.toggleTorch();
                setState(() => _torchOn = !_torchOn);
              },
              icon: Icon(
                _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              ),
            ),
            IconButton(
              tooltip: s.tr('Switch Camera', 'تبديل الكاميرا'),
              onPressed: () => _scannerController?.switchCamera(),
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DemoModeBanner(visible: _isDemoFallback),

          // Camera Scanner Viewport
          if (widget.enableCameraPreview && _scannerController != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 250,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _scannerController,
                      onDetect: _onBarcodeDetected,
                      errorBuilder: (ctx, error) => Container(
                        color: const Color(0xFF111827),
                        padding: const EdgeInsets.all(20),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off_outlined,
                              color: Colors.white70,
                              size: 40,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              s.tr(
                                'Camera unavailable on this device. Use manual QR token verification below.',
                                'الكاميرا غير متاحة على هذا الجهاز. استخدم التحقق اليدوي للرمز أدناه.',
                              ),
                              style: const TextStyle(color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.white,
                              width: 2.5,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 14),

          // Manual Token Entry (Accessibility & Fallback)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.tr('Verify QR Token', 'التحقق من رمز QR'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('qr_manual_input'),
                    controller: _manualTokenController,
                    decoration: InputDecoration(
                      labelText: s.tr('Scanned or Pasted QR Token', 'رمز QR'),
                      hintText: 'ABQR:V1:AB-2026-04829:VALID',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('qr_verify_btn'),
                      onPressed: _verifying
                          ? null
                          : () => _verifyToken(_manualTokenController.text),
                      icon: _verifying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_outlined),
                      label: Text(
                        s.tr('Verify with Backend', 'تحقق عبر الخادم'),
                      ),
                    ),
                  ),
                  if (config.allowDemoFallback) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: Text(s.tr('Test Valid', 'تجربة صالح')),
                          onPressed: () {
                            const sample = 'ABQR:V1:AB-2026-04829:VALID:DEMO';
                            _manualTokenController.text = sample;
                            _verifyToken(sample);
                          },
                        ),
                        ActionChip(
                          label: Text(s.tr('Test Expired', 'تجربة منتهي')),
                          onPressed: () {
                            const sample = 'ABQR:V1:AB-2026-04829:EXPIRED:DEMO';
                            _manualTokenController.text = sample;
                            _verifyToken(sample);
                          },
                        ),
                        ActionChip(
                          label: Text(s.tr('Test Invalid', 'تجربة غير صالح')),
                          onPressed: () {
                            const sample = 'INVALID-TOKEN-XYZ';
                            _manualTokenController.text = sample;
                            _verifyToken(sample);
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          if (_result != null) _VerificationResultCard(result: _result!),
        ],
      ),
    );
  }
}

class _VerificationResultCard extends StatelessWidget {
  const _VerificationResultCard({required this.result});

  final QrVerificationResult result;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);

    final (bg, fg, icon) = switch (result.status) {
      QrVerificationStatus.valid => (
        const Color(0xFFE8F5E9),
        const Color(0xFF1B5E20),
        Icons.verified_rounded,
      ),
      QrVerificationStatus.expired => (
        const Color(0xFFFFF3E0),
        const Color(0xFFE65100),
        Icons.timer_off_rounded,
      ),
      QrVerificationStatus.invalid || QrVerificationStatus.revoked => (
        const Color(0xFFFFEBEE),
        const Color(0xFFB71C1C),
        Icons.gpp_bad_rounded,
      ),
    };

    return Card(
      key: Key('qr_result_${result.status.wireValue}'),
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: fg, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.tr(result.status.labelEn, result.status.labelAr),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(result.message, style: TextStyle(color: fg)),
            if (result.status == QrVerificationStatus.valid) ...[
              const Divider(height: 20),
              if (result.beneficiaryName != null)
                Text(
                  '${s.tr('Beneficiary:', 'المستفيد:')} ${result.beneficiaryName}',
                  style: TextStyle(color: fg, fontWeight: FontWeight.w700),
                ),
              if (result.beneficiaryRef != null)
                Text(
                  '${s.tr('Reference:', 'الرقم المرجعي:')} ${result.beneficiaryRef}',
                  style: TextStyle(color: fg),
                ),
              if (result.shelterName != null)
                Text(
                  '${s.tr('Shelter:', 'مركز الإيواء:')} ${result.shelterName}',
                  style: TextStyle(color: fg),
                ),
              if (result.householdSize != null)
                Text(
                  '${s.tr('Household Size:', 'عدد الأفراد:')} ${result.householdSize}',
                  style: TextStyle(color: fg),
                ),
            ],
            if (result.expiredAt != null) ...[
              const SizedBox(height: 6),
              Text(
                '${s.tr('Expired at:', 'انتهى في:')} ${DateFormat.yMMMd().add_jm().format(result.expiredAt!)}',
                style: TextStyle(color: fg, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
