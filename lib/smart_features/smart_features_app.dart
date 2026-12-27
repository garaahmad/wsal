import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/routing/route_names.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import 'smart_features_routes.dart';

/// Standalone host shell useful for isolated smart-feature widget tests.
///
/// In production, `AccessBridgeApp` (`lib/app.dart`) mounts
/// [SmartFeaturesHubScreen] and [SmartFeaturesRouter.buildFeatureRoutes]
/// directly inside Core Flutter's `appRouterProvider` using Core's
/// Material 3 `AppTheme`, `AppLocalizations`, `AuthController`, and `DioClient`.
class AccessBridgeSmartFeaturesApp extends StatelessWidget {
  const AccessBridgeSmartFeaturesApp({super.key});

  @override
  Widget build(BuildContext context) {
    final router = GoRouter(
      initialLocation: SmartFeaturePaths.hub,
      routes: <RouteBase>[
        GoRoute(
          path: SmartFeaturePaths.hub,
          builder: (context, state) => const SmartFeaturesHubScreen(),
        ),
        ...SmartFeaturesRouter.buildFeatureRoutes(),
      ],
    );

    return MaterialApp.router(
      title: 'AccessBridge Smart Mobile',
      debugShowCheckedModeBanner: false,
      supportedLocales: const <Locale>[
        Locale('en'),
        Locale('ar'),
      ],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0E7C66),
        ),
        useMaterial3: true,
      ),
      routerConfig: router,
    );
  }
}

/// Role-aware launcher hub surfacing all AccessBridge smart & offline modules
/// using Core Flutter's Material 3 theme, localization, and auth context.
class SmartFeaturesHubScreen extends ConsumerWidget {
  const SmartFeaturesHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final role = authState.role;
    final isStaff = role == null || RouteNames.staffRoles.contains(role);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    final allModules = <({
      String title,
      String subtitle,
      IconData icon,
      String route,
      bool staffOnly,
    })>[
      (
        title: isArabic ? 'نماذج العمل بدون إنترنت' : 'Offline Field Forms',
        subtitle: isArabic
            ? 'تسجيل المستفيدين والاحتياجات وطلبات الخدمة محلياً'
            : 'Beneficiaries, needs & service requests saved to SQLite',
        icon: Icons.offline_pin_outlined,
        route: SmartFeaturePaths.offlineForms,
        staffOnly: true,
      ),
      (
        title: isArabic ? 'طابور المزامنة والتعارضات' : 'Sync Queue & Conflicts',
        subtitle: isArabic
            ? 'مزامنة موثوقة وإعادة المحاولة ومعالجة تعارضات 409'
            : 'Idempotent sync engine, retries & 409 conflict resolution',
        icon: Icons.sync_outlined,
        route: SmartFeaturePaths.syncQueue,
        staffOnly: true,
      ),
      (
        title: isArabic ? 'منسّق الشكاوى الذكي' : 'AI Complaint Formatter',
        subtitle: isArabic
            ? 'صياغة بالعربية الفلسطينية أو الإنجليزية مع موافقة المستخدم'
            : 'Palestinian Arabic & English drafting with user approval',
        icon: Icons.auto_awesome_outlined,
        route: SmartFeaturePaths.aiComplaint,
        staffOnly: false,
      ),
      (
        title: isArabic ? 'استيراد المستندات بالذكاء الاصطناعي' : 'OCR Document Import',
        subtitle: isArabic
            ? 'استخراج Gemini من الصور وملفات PDF مع المراجعة البشرية'
            : 'Gemini extraction from camera/gallery/PDF with review gate',
        icon: Icons.document_scanner_outlined,
        route: SmartFeaturePaths.ocrImport,
        staffOnly: true,
      ),
      (
        title: isArabic ? 'مراجعة التكرارات' : 'Duplicate Detection',
        subtitle: isArabic
            ? 'تنبيهات التكرار والمساعدات المكررة بدون دمج تلقائي'
            : 'Beneficiary & repeated aid warnings (manual review only)',
        icon: Icons.content_copy_outlined,
        route: SmartFeaturePaths.duplicates,
        staffOnly: true,
      ),
      (
        title: isArabic ? 'التحقق الآمن برمز QR' : 'Secure QR Verification',
        subtitle: isArabic
            ? 'رموز مؤقتة بدون بيانات شخصية وتحقق من الخادم'
            : 'Opaque non-PII QR display & backend token verification',
        icon: Icons.qr_code_scanner_outlined,
        route: SmartFeaturePaths.qrSecurity,
        staffOnly: false,
      ),
      (
        title: isArabic ? 'الإشعارات الذكية' : 'Smart Notifications',
        subtitle: isArabic
            ? 'صندوق إشعارات متزامن مع الخادم والتوجيه المباشر'
            : 'In-app inbox, read/unread sync & deep-link routing',
        icon: Icons.notifications_outlined,
        route: SmartFeaturePaths.notifications,
        staffOnly: false,
      ),
      (
        title: isArabic ? 'تحليلات التغطية' : 'Coverage Analytics',
        subtitle: isArabic
            ? 'فصل المساعدات المسلّمة فعلياً عن المخطط لها وجودة البيانات'
            : 'Delivered vs. planned aid, coverage & data quality',
        icon: Icons.analytics_outlined,
        route: SmartFeaturePaths.coverageAnalytics,
        staffOnly: true,
      ),
      (
        title: isArabic ? 'الخريطة التشغيلية' : 'Operational Map',
        subtitle: isArabic
            ? 'مراكز الإيواء ونقاط الخدمة والمنظمات الإنسانية المعتمدة'
            : 'Authorized shelters, service points & availability',
        icon: Icons.map_outlined,
        route: SmartFeaturePaths.operationalMap,
        staffOnly: false,
      ),
    ];

    final visibleModules = allModules
        .where((m) => isStaff || !m.staffOnly)
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isArabic ? 'الأدوات الذكية' : 'AccessBridge Smart Modules',
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: visibleModules.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = visibleModules[index];
          return Card(
            child: ListTile(
              key: Key('smart_hub_tile_${item.route}'),
              leading: CircleAvatar(child: Icon(item.icon)),
              title: Text(item.title),
              subtitle: Text(item.subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(item.route),
            ),
          );
        },
      ),
    );
  }
}
