import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';
import '../services/pdf_report_service.dart';

/// Feature 11: PDF Export UI supporting Beneficiary Reports, Aid History,
/// and Request Summaries in both Arabic (RTL) and English (LTR).
class PdfExportScreen extends ConsumerStatefulWidget {
  const PdfExportScreen({super.key, this.initialType});

  final PdfReportType? initialType;

  @override
  ConsumerState<PdfExportScreen> createState() => _PdfExportScreenState();
}

class _PdfExportScreenState extends ConsumerState<PdfExportScreen> {
  final _pdfService = const PdfReportService();
  late PdfReportType _selectedType;
  Locale _pdfLocale = const Locale('ar');
  bool _generating = false;
  int? _lastGeneratedBytes;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType ?? PdfReportType.beneficiaryReport;
  }

  Future<void> _exportPdf(
    BeneficiaryDashboardData data, {
    required bool shareOnly,
  }) async {
    setState(() => _generating = true);
    try {
      final bytes = await _pdfService.buildReport(
        type: _selectedType,
        locale: _pdfLocale,
        dashboardData: data,
      );
      if (mounted) {
        setState(() => _lastGeneratedBytes = bytes.length);
      }

      final filename =
          'accessbridge_${_selectedType.wireValue}_${_pdfLocale.languageCode}.pdf';

      if (shareOnly) {
        await Printing.sharePdf(bytes: bytes, filename: filename);
      } else {
        await Printing.layoutPdf(
          name: filename,
          onLayout: (_) async => bytes,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.s.tr(
                'PDF generated (${_lastGeneratedBytes ?? 0} bytes). Print/share dialog unavailable on this host.',
                'تم إنشاء ملف PDF. نافذة الطباعة أو المشاركة غير متاحة على هذا الجهاز.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final dashboardAsync = ref.watch(beneficiaryDashboardProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.pdfExport)),
      body: dashboardAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(beneficiaryDashboardProvider),
        ),
        data: (result) {
          final data = result.data;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DemoModeBanner(visible: result.isDemoFallback),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Select Report Type', 'اختر نوع التقرير'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      RadioGroup<PdfReportType>(
                        groupValue: _selectedType,
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _selectedType = value);
                          }
                        },
                        child: Column(
                          children: PdfReportType.values
                              .map(
                                (type) => RadioListTile<PdfReportType>(
                                  contentPadding: EdgeInsets.zero,
                                  value: type,
                                  title: Text(
                                    s.tr(type.labelEn, type.labelAr),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      const Divider(height: 24),
                      Text(
                        s.tr('PDF Document Language', 'لغة ملف PDF'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'ar',
                            label: Text('العربية (RTL)'),
                            icon: Icon(Icons.translate_rounded),
                          ),
                          ButtonSegment(
                            value: 'en',
                            label: Text('English (LTR)'),
                            icon: Icon(Icons.language_rounded),
                          ),
                        ],
                        selected: {_pdfLocale.languageCode},
                        onSelectionChanged: (set) {
                          if (set.isNotEmpty) {
                            setState(() => _pdfLocale = Locale(set.first));
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('pdf_preview_print_btn'),
                              onPressed: _generating
                                  ? null
                                  : () => _exportPdf(data, shareOnly: false),
                              icon: _generating
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.picture_as_pdf_rounded),
                              label: Text(
                                s.tr('Preview / Print', 'معاينة / طباعة'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('pdf_share_btn'),
                              onPressed: _generating
                                  ? null
                                  : () => _exportPdf(data, shareOnly: true),
                              icon: const Icon(Icons.share_outlined),
                              label: Text(s.tr('Share PDF', 'مشاركة PDF')),
                            ),
                          ),
                        ],
                      ),
                      if (_lastGeneratedBytes != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          s.tr(
                            'Last PDF generated successfully (${(_lastGeneratedBytes! / 1024).toStringAsFixed(1)} KB).',
                            'تم إنشاء ملف PDF بنجاح (${(_lastGeneratedBytes! / 1024).toStringAsFixed(1)} كيلوبايت).',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Included Data Summary', 'ملخص البيانات المشمولة'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.badge_outlined),
                        title: Text(data.profile.fullName),
                        subtitle: Text(data.profile.referenceNumber),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(
                          '${data.needs.length} ${s.tr('Needs', 'احتياجات')} • ${data.serviceRequests.length} ${s.tr('Service Requests', 'طلبات خدمات')}',
                        ),
                        subtitle: Text(
                          '${data.aidHistory.length} ${s.tr('Verified aid deliveries', 'مساعدات موثقة')}',
                        ),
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
