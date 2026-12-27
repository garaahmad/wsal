import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';

/// Lightweight bilingual helper for AccessBridge feature modules that delegates
/// directly to Core's [AppLocalizations] and [Locale] (no duplicate locale state).
class FeatureStrings {
  const FeatureStrings(this.locale);

  final Locale locale;

  bool get isArabic => locale.languageCode == 'ar';

  TextDirection get textDirection =>
      isArabic ? TextDirection.rtl : TextDirection.ltr;

  String tr(String en, String ar) => isArabic ? ar : en;

  static FeatureStrings of(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    if (l10n != null) return FeatureStrings(l10n.locale);
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('en');
    return FeatureStrings(locale);
  }

  // Common labels shared across features
  String get appTitle => tr('AccessBridge', 'جسر الوصول');
  String get retry => tr('Retry', 'إعادة المحاولة');
  String get cancel => tr('Cancel', 'إلغاء');
  String get save => tr('Save', 'حفظ');
  String get submit => tr('Submit', 'إرسال');
  String get confirm => tr('Confirm', 'تأكيد');
  String get close => tr('Close', 'إغلاق');
  String get search => tr('Search', 'بحث');
  String get all => tr('All', 'الكل');
  String get viewAll => tr('View all', 'عرض الكل');
  String get loading => tr('Loading...', 'جاري التحميل...');
  String get noData => tr('No records available yet.', 'لا توجد بيانات متاحة حالياً.');
  String get requiredField => tr('This field is required', 'هذا الحقل مطلوب');

  // Honest integration adapter banner (never hides unverified endpoints)
  String get demoBannerTitle => tr(
    'Integration Preview — Backend Endpoint Not Connected',
    'معاينة التكامل — نقطة النهاية للخادم غير متصلة حالياً',
  );
  String get demoBannerSubtitle => tr(
    'Live API request could not reach this endpoint. Showing clearly labeled preview adapter data (disabled in production).',
    'تعذر الوصول إلى نقطة نهاية الخادم الحقيقي. يتم عرض بيانات محوّل معاينة مؤقتاً (معطّل تماماً في بيئة الإنتاج).',
  );

  // Feature navigation labels
  String get dashboard => tr('Dashboard', 'لوحة التحكم');
  String get needs => tr('Needs', 'الاحتياجات');
  String get requests => tr('Service Requests', 'طلبات الخدمات');
  String get aidHistory => tr('Aid History', 'سجل المساعدات');
  String get complaints => tr('Confidential Complaints', 'الشكاوى السرية');
  String get opportunities => tr('Opportunities', 'الفرص');
  String get notifications => tr('Notifications', 'الإشعارات');
  String get map => tr('Service Map', 'خريطة الخدمات');
  String get qrCode => tr('My QR Pass', 'رمز QR الخاص بي');
  String get qrScanner => tr('Scan Beneficiary QR', 'مسح رمز QR');
  String get pdfExport => tr('PDF Reports', 'تقارير PDF');
  String get registration => tr('Beneficiary Registration', 'تسجيل مستفيد وأسرة');

  String roleLabel(String wireRole) {
    return switch (wireRole) {
      'beneficiary' => tr('Beneficiary', 'مستفيد'),
      'organization_manager' => tr('Organization Manager', 'مدير المنظمة'),
      'shelter_manager' => tr('Shelter Manager', 'مدير الملجأ'),
      'super_admin' => tr('Super Admin', 'مدير النظام'),
      'field_worker' => tr('Field Worker', 'عامل ميداني'),
      _ => wireRole,
    };
  }
}

extension FeatureStringsContextX on BuildContext {
  FeatureStrings get s => FeatureStrings.of(this);
}
