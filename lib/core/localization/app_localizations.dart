import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Manages active UI language (`en` LTR or `ar` RTL).
class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() => const Locale('en');

  void setLocale(Locale locale) {
    if (locale.languageCode == 'ar' || locale.languageCode == 'en') {
      state = locale;
    }
  }

  void toggleLocale() {
    state = state.languageCode == 'ar'
        ? const Locale('en')
        : const Locale('ar');
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);

/// Bilingual localization (Arabic RTL & English LTR) for AccessBridge.
class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  bool get isArabic => locale.languageCode == 'ar';
  TextDirection get textDirection =>
      isArabic ? TextDirection.rtl : TextDirection.ltr;

  /// Picks Arabic or English string cleanly.
  String tr(String en, String ar) => isArabic ? ar : en;

  static AppStrings of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('en');
    return AppStrings(locale);
  }

  // Common UI
  String get appTitle => tr('AccessBridge', 'جسر الوصول');
  String get retry => tr('Retry', 'إعادة المحاولة');
  String get cancel => tr('Cancel', 'إلغاء');
  String get save => tr('Save', 'حفظ');
  String get submit => tr('Submit', 'إرسال');
  String get confirm => tr('Confirm', 'تأكيد');
  String get close => tr('Close', 'إغلاق');
  String get search => tr('Search', 'بحث');
  String get filter => tr('Filter', 'تصفية');
  String get all => tr('All', 'الكل');
  String get viewAll => tr('View all', 'عرض الكل');
  String get loading => tr('Loading...', 'جارٍ التحميل...');
  String get noData => tr('No records available yet.', 'لا توجد بيانات متاحة حالياً.');
  String get requiredField => tr('This field is required', 'هذا الحقل مطلوب');
  String get switchLanguage => tr('العربية', 'English');
  String get demoBannerTitle => tr(
    'Demo Mode — Backend Unavailable',
    'الوضع التجريبي — الخادم غير متصل',
  );
  String get demoBannerSubtitle => tr(
    'Showing clearly labeled sample data until live API endpoints respond.',
    'يتم عرض بيانات تجريبية موضّحة مؤقتاً حتى تتوفر استجابة الخادم الحقيقي.',
  );

  // Navigation & Roles
  String get dashboard => tr('Dashboard', 'لوحة التحكم');
  String get needs => tr('Needs', 'الاحتياجات');
  String get requests => tr('Requests', 'الطلبات');
  String get aidHistory => tr('Aid History', 'سجل المساعدات');
  String get complaints => tr('Complaints', 'الشكاوى السرية');
  String get opportunities => tr('Opportunities', 'الفرص');
  String get notifications => tr('Notifications', 'الإشعارات');
  String get map => tr('Service Map', 'خريطة الخدمات');
  String get qrCode => tr('QR Code', 'رمز QR');
  String get qrScanner => tr('Scan QR', 'مسح رمز QR');
  String get pdfExport => tr('PDF Reports', 'تقارير PDF');
  String get registration => tr('Registration', 'التسجيل');
  String get roleSwitcher => tr('Switch Role (Preview)', 'تبديل الدور (معاينة)');

  // Roles
  String roleLabel(String wireRole) {
    return switch (wireRole) {
      'beneficiary' => tr('Beneficiary', 'مستفيد'),
      'organization_manager' => tr('Organization', 'مؤسسة / منظمة'),
      'shelter_manager' => tr('Shelter Manager', 'مدير مركز الإيواء'),
      'super_admin' => tr('Super Admin', 'المشرف العام'),
      'field_worker' => tr('Field Worker', 'عامل ميداني'),
      _ => wireRole,
    };
  }
}

/// Extension on [BuildContext] for ergonomic bilingual localization.
extension AppStringsContextX on BuildContext {
  AppStrings get s => AppStrings.of(this);
}
