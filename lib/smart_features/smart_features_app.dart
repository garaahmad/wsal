import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'smart_features_routes.dart';

/// Standalone host shell for the `feature/flutter-smart-features` branch.
///
/// Core Flutter can embed [SmartFeaturesHubScreen] or spread
/// [SmartFeaturesRouter.buildFeatureRoutes] inside its authenticated app shell.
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

/// Launcher dashboard showcasing all isolated AccessBridge smart & offline modules.
class SmartFeaturesHubScreen extends ConsumerWidget {
  const SmartFeaturesHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = <({
      String title,
      String subtitle,
      IconData icon,
      String route,
    })>[
      (
        title: 'Offline Field Forms',
        subtitle: 'Beneficiaries, needs & service requests saved to SQLite',
        icon: Icons.offline_pin_outlined,
        route: SmartFeaturePaths.offlineForms,
      ),
      (
        title: 'Sync Queue & Conflicts',
        subtitle: 'Idempotent sync engine, retries & 409 conflict resolution',
        icon: Icons.sync_outlined,
        route: SmartFeaturePaths.syncQueue,
      ),
      (
        title: 'AI Complaint Formatter',
        subtitle: 'Palestinian Arabic & English drafting with user approval',
        icon: Icons.auto_awesome_outlined,
        route: SmartFeaturePaths.aiComplaint,
      ),
      (
        title: 'OCR Document Import',
        subtitle: 'Camera/Image/PDF upload, missing fields & review gate',
        icon: Icons.document_scanner_outlined,
        route: SmartFeaturePaths.ocrImport,
      ),
      (
        title: 'Duplicate Detection',
        subtitle: 'Beneficiary & repeated aid warnings (manual review only)',
        icon: Icons.content_copy_outlined,
        route: SmartFeaturePaths.duplicates,
      ),
      (
        title: 'Secure QR Verification',
        subtitle: 'Opaque non-PII QR display & backend token verification',
        icon: Icons.qr_code_scanner_outlined,
        route: SmartFeaturePaths.qrSecurity,
      ),
      (
        title: 'Smart Notifications',
        subtitle: 'In-app inbox, read/unread sync & deep-link routing',
        icon: Icons.notifications_outlined,
        route: SmartFeaturePaths.notifications,
      ),
      (
        title: 'Coverage Analytics',
        subtitle: 'Delivered vs. planned aid, coverage & data quality',
        icon: Icons.analytics_outlined,
        route: SmartFeaturePaths.coverageAnalytics,
      ),
      (
        title: 'Operational Map',
        subtitle: 'Authorized shelters, service points & availability',
        icon: Icons.map_outlined,
        route: SmartFeaturePaths.operationalMap,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('AccessBridge Smart Modules'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: modules.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = modules[index];
          return Card(
            child: ListTile(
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
