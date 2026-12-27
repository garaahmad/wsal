import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';

/// Feature 12 (Part A): Display Beneficiary QR with signed short-lived token,
/// reference number, live expiry countdown, and refresh action.
class BeneficiaryQrScreen extends ConsumerStatefulWidget {
  const BeneficiaryQrScreen({super.key});

  @override
  ConsumerState<BeneficiaryQrScreen> createState() =>
      _BeneficiaryQrScreenState();
}

class _BeneficiaryQrScreenState extends ConsumerState<BeneficiaryQrScreen> {
  Timer? _ticker;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _refreshToken() async {
    setState(() => _refreshing = true);
    try {
      await ref
          .read(accessBridgeRepositoryProvider)
          .fetchBeneficiaryQrToken(forceRefresh: true);
      ref.invalidate(beneficiaryQrTokenProvider);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final qrAsync = ref.watch(beneficiaryQrTokenProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Beneficiary QR Pass', 'بطاقة QR للمستفيد')),
      ),
      body: qrAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(beneficiaryQrTokenProvider),
        ),
        data: (result) {
          final qr = result.data;
          final remaining = qr.expiresAt.difference(DateTime.now());
          final expired = remaining.isNegative;
          final mins = remaining.inMinutes.clamp(0, 99);
          final secs = (remaining.inSeconds % 60).clamp(0, 59);

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              DemoModeBanner(visible: result.isDemoFallback),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        qr.beneficiaryName,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        qr.shelterName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: expired
                                ? theme.colorScheme.error
                                : theme.colorScheme.outlineVariant,
                            width: 1.5,
                          ),
                        ),
                        child: QrImageView(
                          key: const Key('beneficiary_qr_widget'),
                          data: qr.token,
                          version: QrVersions.auto,
                          size: 220,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SelectableText(
                        qr.beneficiaryRef,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Chip(
                        avatar: Icon(
                          expired
                              ? Icons.timer_off_outlined
                              : Icons.timer_outlined,
                          size: 16,
                          color: expired
                              ? theme.colorScheme.error
                              : theme.colorScheme.primary,
                        ),
                        label: Text(
                          expired
                              ? s.tr(
                                  'Token expired — tap refresh',
                                  'انتهت صلاحية الرمز — اضغط للتحديث',
                                )
                              : s.tr(
                                  'Expires in ${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}',
                                  'ينتهي خلال ${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}',
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: qr.token),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      s.tr(
                                        'QR token copied for testing/manual verification',
                                        'تم نسخ رمز QR للتحقق اليدوي',
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: Text(s.tr('Copy Token', 'نسخ الرمز')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('qr_refresh_btn'),
                              onPressed: _refreshing ? null : _refreshToken,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(s.tr('Refresh QR', 'تحديث QR')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.tr(
                          'Show this QR code to authorized shelter or NGO staff during aid distribution. Short-lived signed tokens prevent misuse.',
                          'اعرض هذا الرمز لموظفي المركز أو المنظمة المعتمدة أثناء استلام المساعدة. الرموز قصيرة الصلاحية تمنع سوء الاستخدام.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
