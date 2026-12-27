import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../shared/models/feature_models.dart';

enum PdfReportType {
  beneficiaryReport('beneficiary_report', 'Beneficiary Report', 'تقرير المستفيد والأسرة'),
  aidHistory('aid_history', 'Aid History Report', 'تقرير سجل المساعدات'),
  requestSummary('request_summary', 'Request Summary Report', 'ملخص الاحتياجات والطلبات');

  const PdfReportType(this.wireValue, this.labelEn, this.labelAr);
  final String wireValue;
  final String labelEn;
  final String labelAr;

  static PdfReportType fromWire(String? raw) {
    return values.firstWhere(
      (e) => e.wireValue == raw?.trim().toLowerCase(),
      orElse: () => PdfReportType.beneficiaryReport,
    );
  }
}

/// Feature 11: Generates bilingual (Arabic RTL & English LTR) PDF reports
/// using bundled NotoSansArabic & DejaVuSans fonts (100% offline-capable).
class PdfReportService {
  const PdfReportService();

  Future<pw.ThemeData> _loadTheme({required bool isArabic}) async {
    final arabicRegular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
    );
    final arabicBold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf'),
    );
    final latinRegular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
    );
    final latinBold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
    );

    return isArabic
        ? pw.ThemeData.withFont(
            base: arabicRegular,
            bold: arabicBold,
            fontFallback: [latinRegular, latinBold],
          )
        : pw.ThemeData.withFont(
            base: latinRegular,
            bold: latinBold,
            fontFallback: [arabicRegular, arabicBold],
          );
  }

  Future<Uint8List> buildReport({
    required PdfReportType type,
    required Locale locale,
    required BeneficiaryDashboardData dashboardData,
  }) async {
    final isArabic = locale.languageCode == 'ar';
    final theme = await _loadTheme(isArabic: isArabic);
    final doc = pw.Document(
      title: isArabic ? type.labelAr : type.labelEn,
      author: 'AccessBridge',
    );
    final dir = isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final dateFmt = DateFormat('yyyy-MM-dd');
    final generatedOn = dateFmt.format(DateTime.now());
    final profile = dashboardData.profile;

    String t(String en, String ar) => isArabic ? ar : en;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        textDirection: dir,
        margin: const pw.EdgeInsets.all(28),
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.teal700, width: 1.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: isArabic
                    ? pw.CrossAxisAlignment.end
                    : pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    t('AccessBridge Humanitarian Platform', 'منصة جسر الوصول الإنسانية'),
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.teal800,
                    ),
                    textDirection: dir,
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    t(type.labelEn, type.labelAr),
                    style: const pw.TextStyle(fontSize: 11),
                    textDirection: dir,
                  ),
                ],
              ),
              pw.Text(
                '${t('Date:', 'التاريخ:')} $generatedOn',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
                textDirection: dir,
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Align(
          alignment: isArabic
              ? pw.Alignment.centerLeft
              : pw.Alignment.centerRight,
          child: pw.Text(
            '${t('Page', 'صفحة')} ${ctx.pageNumber} / ${ctx.pagesCount} — AccessBridge',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
            textDirection: dir,
          ),
        ),
        build: (_) {
          final widgets = <pw.Widget>[
            pw.SizedBox(height: 12),
            // Common beneficiary header block
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.teal50,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.teal200),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text(
                    '${t('Beneficiary:', 'المستفيد:')} ${profile.fullName}',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    textDirection: dir,
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '${t('Reference Number:', 'الرقم المرجعي:')} ${profile.referenceNumber}',
                    style: const pw.TextStyle(fontSize: 10),
                    textDirection: dir,
                  ),
                  pw.Text(
                    '${t('Shelter:', 'مركز الإيواء:')} ${profile.shelterName}',
                    style: const pw.TextStyle(fontSize: 10),
                    textDirection: dir,
                  ),
                  pw.Text(
                    '${t('Household Size:', 'حجم الأسرة:')} ${profile.householdSize}',
                    style: const pw.TextStyle(fontSize: 10),
                    textDirection: dir,
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
          ];

          if (type == PdfReportType.beneficiaryReport) {
            widgets.addAll([
              pw.Text(
                t('Household Members', 'أفراد الأسرة'),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
                textDirection: dir,
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                headers: [
                  t('Name', 'الاسم'),
                  t('Relationship', 'القرابة'),
                  t('Age', 'العمر'),
                  t('Accessibility Need', 'احتياج إتاحة'),
                ],
                data: profile.householdMembers
                    .map(
                      (m) => [
                        m.fullName,
                        m.relationship,
                        '${m.age}',
                        m.hasDisabilityOrAccessibilityNeed
                            ? t('Yes', 'نعم')
                            : t('No', 'لا'),
                      ],
                    )
                    .toList(),
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                t('Summary Overview', 'ملخص الحالة'),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
                textDirection: dir,
              ),
              pw.SizedBox(height: 4),
              pw.Bullet(
                text:
                    '${t('Registered Needs:', 'الاحتياجات المسجلة:')} ${dashboardData.needs.length}',
              ),
              pw.Bullet(
                text:
                    '${t('Service Requests:', 'طلبات الخدمات:')} ${dashboardData.serviceRequests.length}',
              ),
              pw.Bullet(
                text:
                    '${t('Aid Deliveries Recorded:', 'المساعدات المستلمة:')} ${dashboardData.aidHistory.length}',
              ),
            ]);
          } else if (type == PdfReportType.aidHistory) {
            widgets.addAll([
              pw.Text(
                t('Verified Aid Distribution History', 'سجل توزيع المساعدات الموثق'),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
                textDirection: dir,
              ),
              pw.SizedBox(height: 8),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                headers: [
                  t('Date', 'التاريخ'),
                  t('Aid Type', 'نوع المساعدة'),
                  t('Quantity', 'الكمية'),
                  t('Organization', 'المنظمة'),
                  t('QR Verified', 'توثيق QR'),
                ],
                data: dashboardData.aidHistory
                    .map(
                      (a) => [
                        dateFmt.format(a.distributedAt),
                        a.aidType,
                        a.quantitySummary,
                        a.organizationName,
                        a.verifiedByQr ? t('Yes', 'نعم') : t('No', 'لا'),
                      ],
                    )
                    .toList(),
              ),
            ]);
          } else {
            widgets.addAll([
              pw.Text(
                t('Registered Needs', 'الاحتياجات المسجلة'),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
                textDirection: dir,
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                headers: [
                  t('Ref', 'المرجع'),
                  t('Category', 'الفئة'),
                  t('Urgency', 'الأولوية'),
                  t('Status', 'الحالة'),
                ],
                data: dashboardData.needs
                    .map(
                      (n) => [
                        n.referenceCode,
                        t(n.category.labelEn, n.category.labelAr),
                        t(n.urgency.labelEn, n.urgency.labelAr),
                        t(n.status.labelEn, n.status.labelAr),
                      ],
                    )
                    .toList(),
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                t('Service Requests', 'طلبات الخدمات'),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
                textDirection: dir,
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                headers: [
                  t('Ref', 'المرجع'),
                  t('Service', 'الخدمة'),
                  t('Provider', 'الجهة'),
                  t('Status', 'الحالة'),
                ],
                data: dashboardData.serviceRequests
                    .map(
                      (r) => [
                        r.referenceCode,
                        r.title,
                        r.providerName ?? '-',
                        t(r.status.labelEn, r.status.labelAr),
                      ],
                    )
                    .toList(),
              ),
            ]);
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }
}
