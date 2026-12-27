import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/models/user_role.dart';

/// Complete English (LTR) and Arabic (RTL) localization delegate for AccessBridge.
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ar'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    final instance = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    assert(
      instance != null,
      'No AppLocalizations found in context. Ensure AppLocalizations.delegate '
      'is registered in MaterialApp.localizationsDelegates.',
    );
    return instance ?? const AppLocalizations(Locale('en'));
  }

  bool get isArabic => locale.languageCode == 'ar';

  TextDirection get textDirection =>
      isArabic ? TextDirection.rtl : TextDirection.ltr;

  String _t(String en, String ar) => isArabic ? ar : en;

  // Brand & common
  String get appName => 'AccessBridge';
  String get appTagline => _t(
        'Coordinated humanitarian access for every role.',
        'تنسيق الوصول الإنساني الموثوق لكل دور.',
      );
  String get loading => _t('Loading...', 'جاري التحميل...');
  String get retry => _t('Try again', 'إعادة المحاولة');
  String get cancel => _t('Cancel', 'إلغاء');
  String get confirm => _t('Confirm', 'تأكيد');
  String get close => _t('Close', 'إغلاق');
  String get save => _t('Save', 'حفظ');
  String get next => _t('Next', 'التالي');
  String get back => _t('Back', 'رجوع');
  String get skip => _t('Skip', 'تخطي');
  String get getStarted => _t('Get started', 'ابدأ الآن');
  String get continueLabel => _t('Continue', 'متابعة');
  String get languageName => _t('English', 'العربية');
  String get switchLanguageLabel => _t('العربية', 'English');
  String get verified => _t('Verified', 'موثّق');
  String get pendingVerification => _t('Pending verification', 'بانتظار التوثيق');
  String get somethingWentWrong => _t('Something went wrong', 'حدث خطأ ما');
  String get noDataAvailable => _t('Nothing here yet', 'لا توجد بيانات بعد');

  // Splash
  String get splashStatus => _t(
        'Preparing secure workspace...',
        'جاري تجهيز مساحة العمل الآمنة...',
      );

  // Onboarding
  String get onboardingTitle1 => _t(
        'Unified Aid Coordination',
        'تنسيق موحّد للمساعدات',
      );
  String get onboardingBody1 => _t(
        'Connect shelters, humanitarian organizations, field teams, and beneficiaries in one reliable platform.',
        'اربط الملاجئ والمنظمات الإنسانية والفرق الميدانية والمستفيدين في منصة واحدة موثوقة.',
      );
  String get onboardingTitle2 => _t(
        'Role-Focused Workspaces',
        'مساحات عمل مخصّصة لكل دور',
      );
  String get onboardingBody2 => _t(
        'Every team member sees the tools, workflows, and alerts tailored to their operational responsibilities.',
        'يحصل كل عضو على الأدوات وسير العمل والتنبيهات المصممة لمسؤولياته الميدانية والإدارية.',
      );
  String get onboardingTitle3 => _t(
        'Secure & Resilient Access',
        'وصول آمن وموثوق',
      );
  String get onboardingBody3 => _t(
        'Encrypted session storage, backend-verified permissions, and seamless English and Arabic support.',
        'تخزين مشفّر للجلسات، وصلاحيات موثّقة من الخادم، ودعم كامل للغتين العربية والإنجليزية.',
      );

  // Auth
  String get signIn => _t('Sign in', 'تسجيل الدخول');
  String get signInTitle => _t('Welcome back', 'مرحباً بعودتك');
  String get signInSubtitle => _t(
        'Sign in with your AccessBridge account to continue.',
        'سجّل الدخول بحسابك في AccessBridge للمتابعة.',
      );
  String get createAccount => _t('Create account', 'إنشاء حساب');
  String get registerTitle => _t('Create your account', 'أنشئ حسابك');
  String get registerSubtitle => _t(
        'Join AccessBridge to access role-tailored coordination tools.',
        'انضم إلى AccessBridge للوصول إلى أدوات التنسيق المخصّصة لدورك.',
      );
  String get emailLabel => _t('Email address', 'البريد الإلكتروني');
  String get emailHint => _t('name@organization.org', 'name@organization.org');
  String get passwordLabel => _t('Password', 'كلمة المرور');
  String get passwordHint => _t('Enter your password', 'أدخل كلمة المرور');
  String get confirmPasswordLabel => _t('Confirm password', 'تأكيد كلمة المرور');
  String get confirmPasswordHint =>
      _t('Re-enter your password', 'أعد إدخال كلمة المرور');
  String get fullNameLabel => _t('Full name', 'الاسم الكامل');
  String get fullNameHint => _t('e.g. Layla Mansour', 'مثال: ليلى منصور');
  String get phoneLabel => _t('Phone number (optional)', 'رقم الهاتف (اختياري)');
  String get phoneHint => _t('+970 59 000 0000', '+970 59 000 0000');
  String get requestedRoleLabel => _t('Account role', 'الدور المطلوب');
  String get roleVerificationHint => _t(
        'Final role permissions are always verified and enforced by the backend server.',
        'يتم التحقق من صلاحيات الدور وفرضها دائماً من قِبل الخادم.',
      );
  String get showPassword => _t('Show password', 'إظهار كلمة المرور');
  String get hidePassword => _t('Hide password', 'إخفاء كلمة المرور');
  String get noAccountPrompt =>
      _t("Don't have an account?", 'ليس لديك حساب؟');
  String get haveAccountPrompt =>
      _t('Already have an account?', 'لديك حساب بالفعل؟');
  String get signOut => _t('Sign out', 'تسجيل الخروج');
  String get signOutConfirmTitle => _t('Sign out of AccessBridge?', 'تسجيل الخروج من AccessBridge؟');
  String get signOutConfirmBody => _t(
        'Your encrypted session tokens will be cleared from this device.',
        'سيتم حذف رموز الجلسة المشفّرة من هذا الجهاز.',
      );
  String get sessionExpiredMessage => _t(
        'Your session expired. Please sign in again.',
        'انتهت صلاحية جلستك. يرجى تسجيل الدخول مرة أخرى.',
      );

  // Validation
  String get validationEmailRequired =>
      _t('Email address is required.', 'البريد الإلكتروني مطلوب.');
  String get validationEmailInvalid =>
      _t('Enter a valid email address.', 'أدخل عنوان بريد إلكتروني صالحاً.');
  String get validationPasswordRequired =>
      _t('Password is required.', 'كلمة المرور مطلوبة.');
  String get validationPasswordTooShort => _t(
        'Password must be at least 8 characters.',
        'يجب أن تتكون كلمة المرور من 8 أحرف على الأقل.',
      );
  String get validationPasswordComplexity => _t(
        'Include at least one uppercase letter, lowercase letter, and number.',
        'يجب أن تحتوي على حرف كبير وحرف صغير ورقم واحد على الأقل.',
      );
  String get validationConfirmPasswordRequired =>
      _t('Please confirm your password.', 'يرجى تأكيد كلمة المرور.');
  String get validationPasswordsDoNotMatch =>
      _t('Passwords do not match.', 'كلمتا المرور غير متطابقتين.');
  String get validationFullNameRequired =>
      _t('Full name is required.', 'الاسم الكامل مطلوب.');
  String get validationFullNameTooShort => _t(
        'Full name must be at least 2 characters.',
        'يجب أن يتكون الاسم الكامل من حرفين على الأقل.',
      );
  String get validationPhoneInvalid =>
      _t('Enter a valid phone number.', 'أدخل رقم هاتف صالحاً.');

  // Roles
  String roleLabel(UserRole role) {
    return switch (role) {
      UserRole.superAdmin => _t('Super Admin', 'مدير النظام'),
      UserRole.shelterManager => _t('Shelter Manager', 'مدير الملجأ'),
      UserRole.organizationManager => _t('Organization Manager', 'مدير المنظمة'),
      UserRole.fieldWorker => _t('Field Worker', 'عامل ميداني'),
      UserRole.beneficiary => _t('Beneficiary', 'مستفيد'),
    };
  }

  String roleDescription(UserRole role) {
    return switch (role) {
      UserRole.superAdmin => _t(
          'Platform governance, audit logs, and role oversight.',
          'حوكمة المنصة وسجلات التدقيق والإشراف على الأدوار.',
        ),
      UserRole.shelterManager => _t(
          'Shelter capacity, intake coordination, and supply readiness.',
          'إدارة سعة الملاجئ وتنسيق الاستقبال وجاهزية الإمدادات.',
        ),
      UserRole.organizationManager => _t(
          'Partner programs, team allocation, and aid distribution.',
          'إدارة برامج الشركاء وتوزيع الفرق وتنسيق المساعدات.',
        ),
      UserRole.fieldWorker => _t(
          'On-site intake, case verification, and delivery updates.',
          'التسجيل الميداني والتحقق من الحالات وتحديثات التسليم.',
        ),
      UserRole.beneficiary => _t(
          'Service eligibility, aid requests, and status updates.',
          'أهلية الخدمات وطلبات المساعدة ومتابعة حالة الطلبات.',
        ),
    };
  }

  // Navigation tabs
  String get navDashboard => _t('Dashboard', 'الرئيسية');
  String get navNotifications => _t('Notifications', 'الإشعارات');
  String get navProfile => _t('Profile', 'الملف الشخصي');
  String get navSettings => _t('Settings', 'الإعدادات');

  // Access denied
  String get accessDeniedTitle => _t('Access Restricted', 'الوصول مقيّد');
  String get accessDeniedSubtitle => _t(
        'Your current role does not have access to this workspace. All permissions are also enforced by the server.',
        'دورك الحالي لا يملك صلاحية الوصول إلى هذه المساحة. كما تُفرض جميع الصلاحيات من قِبل الخادم.',
      );
  String get returnToDashboard => _t('Go to my dashboard', 'العودة إلى لوحتي');

  // Dashboards (common + role-specific)
  String welcomeGreeting(String name) => _t('Hello, $name', 'مرحباً، $name');
  String get quickActions => _t('Quick actions', 'إجراءات سريعة');
  String get operationalOverview => _t('Operational overview', 'نظرة تشغيلية');
  String get backendAuthorizationBanner => _t(
        'Role views tailor your workflow. Server-side authorization protects all data and actions.',
        'تخصّص واجهات الأدوار سير عملك، بينما تحمي صلاحيات الخادم جميع البيانات والإجراءات.',
      );

  // Super Admin dashboard
  String get superAdminTitle => _t('System Governance', 'حوكمة النظام');
  String get metricActiveOrgs => _t('Active Organizations', 'المنظمات النشطة');
  String get metricActiveShelters => _t('Active Shelters', 'الملاجئ النشطة');
  String get metricPendingApprovals => _t('Pending Approvals', 'طلبات قيد المراجعة');
  String get metricSystemHealth => _t('API Status', 'حالة الخدمة');
  String get actionManageRoles => _t('Role & Access Policies', 'سياسات الأدوار والصلاحيات');
  String get actionAuditLogs => _t('Security Audit Trail', 'سجل التدقيق الأمني');
  String get actionOrgRegistry => _t('Organization Directory', 'دليل المنظمات');

  // Shelter Manager dashboard
  String get shelterManagerTitle => _t('Shelter Operations', 'عمليات الملجأ');
  String get metricOccupancyRate => _t('Occupancy Rate', 'نسبة الإشغال');
  String get metricAvailableBeds => _t('Available Capacity', 'السعة المتاحة');
  String get metricIntakeQueue => _t('Intake Queue', 'قائمة الاستقبال');
  String get metricSupplyAlerts => _t('Supply Alerts', 'تنبيهات الإمداد');
  String get actionUpdateCapacity => _t('Update Shelter Capacity', 'تحديث سعة الملجأ');
  String get actionReviewIntakes => _t('Review Intake Requests', 'مراجعة طلبات الاستقبال');
  String get actionSupplyInventory => _t('Inventory & Supplies', 'المخزون والإمدادات');

  // Organization Manager dashboard
  String get orgManagerTitle => _t('Organization Hub', 'مركز المنظمة');
  String get metricActivePrograms => _t('Active Programs', 'البرامج النشطة');
  String get metricDeployedWorkers => _t('Field Staff', 'الفرق الميدانية');
  String get metricAidPackages => _t('Aid Distributions', 'عمليات التوزيع');
  String get metricPartnerShelters => _t('Partner Shelters', 'الملاجئ الشريكة');
  String get actionCoordinateAid => _t('Coordinate Distributions', 'تنسيق التوزيعات');
  String get actionAssignTeams => _t('Assign Field Teams', 'توزيع الفرق الميدانية');
  String get actionProgramReports => _t('Impact Reports', 'تقارير الأثر');

  // Field Worker dashboard
  String get fieldWorkerTitle => _t('Field Operations', 'العمليات الميدانية');
  String get metricAssignedCases => _t('Assigned Cases', 'الحالات المسندة');
  String get metricCompletedVisits => _t('Completed Visits', 'الزيارات المكتملة');
  String get metricPendingSync => _t('Pending Updates', 'تحديثات بانتظار المزامنة');
  String get metricNearbyShelters => _t('Assigned Zones', 'المناطق الميدانية');
  String get actionRegisterBeneficiary =>
      _t('Register Field Intake', 'تسجيل حالة ميدانية');
  String get actionLogDelivery => _t('Log Aid Delivery', 'توثيق تسليم مساعدة');
  String get actionFieldChecklist => _t('Daily Route Checklist', 'قائمة المهام اليومية');

  // Beneficiary dashboard
  String get beneficiaryTitle => _t('Support & Services', 'الدعم والخدمات');
  String get metricActiveRequests => _t('Active Requests', 'الطلبات النشطة');
  String get metricScheduledPickups => _t('Upcoming Appointments', 'المواعيد القادمة');
  String get metricAvailableServices => _t('Nearby Services', 'الخدمات القريبة');
  String get metricUnreadUpdates => _t('Status Updates', 'تحديثات الحالة');
  String get actionRequestSupport => _t('Request Assistance', 'طلب مساعدة');
  String get actionFindShelter => _t('Find Shelter Services', 'البحث عن خدمات الملاجئ');
  String get actionTrackStatus => _t('Track My Requests', 'متابعة طلباتي');

  // Profile & Settings
  String get accountDetails => _t('Account details', 'بيانات الحساب');
  String get organizationLabel => _t('Organization', 'المنظمة');
  String get shelterLabel => _t('Assigned shelter', 'الملجأ المخصّص');
  String get memberRoleLabel => _t('Role', 'الدور');
  String get verificationStatusLabel => _t('Verification status', 'حالة التوثيق');
  String get notProvided => _t('Not provided', 'غير متوفر');
  String get preferencesSection => _t('Preferences', 'التفضيلات');
  String get languageSetting => _t('Language', 'اللغة');
  String get languageSubtitle => _t('Switch between English (LTR) and Arabic (RTL)', 'التبديل بين الإنجليزية والعربية (من اليمين إلى اليسار)');
  String get themeSetting => _t('Appearance', 'المظهر');
  String get themeSystem => _t('System', 'النظام');
  String get themeLight => _t('Light', 'فاتح');
  String get themeDark => _t('Dark', 'داكن');
  String get securitySection => _t('Security & Environment', 'الأمان والبيئة');
  String get environmentLabel => _t('Environment', 'بيئة التشغيل');
  String get apiConfigStatusLabel => _t('API configuration', 'إعداد الخادم');
  String get apiConfigured => _t('Configured', 'مُهيّأ');
  String get apiNotConfigured => _t('Not configured', 'غير مُهيّأ');
  String get secureStorageStatusLabel => _t('Token storage', 'تخزين الرموز');
  String get secureStorageEncrypted => _t('Encrypted (KeyStore / Keychain)', 'مشفّر (KeyStore / Keychain)');

  // Notifications
  String get notificationsTitle => _t('Notifications', 'الإشعارات');
  String get markAllRead => _t('Mark all read', 'تحديد الكل كمقروء');
  String get allNotifications => _t('All', 'الكل');
  String get unreadOnly => _t('Unread', 'غير المقروءة');
  String get notificationsEmptyTitle => _t('You are all caught up', 'لا توجد إشعارات جديدة');
  String get notificationsEmptyBody => _t(
        'Important role updates, case alerts, and coordination notices will appear here.',
        'ستظهر هنا التحديثات المهمة وتنبيهات الحالات وإشعارات التنسيق.',
      );
  String get featureReadyNotice => _t(
        'Connected to the core workspace shell and ready for backend workflow integration.',
        'متصل ببنية مساحة العمل وجاهز للربط المباشر مع واجهات الخادم.',
      );
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return AppLocalizations.supportedLocales.any(
      (supported) => supported.languageCode == locale.languageCode,
    );
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
