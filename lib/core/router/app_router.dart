import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/aid_history/presentation/aid_history_screen.dart';
import '../../features/beneficiary_registration/presentation/beneficiary_registration_screen.dart';
import '../../features/complaints/presentation/confidential_complaints_screen.dart';
import '../../features/dashboards/presentation/beneficiary_dashboard_screen.dart';
import '../../features/dashboards/presentation/field_worker_dashboard_screen.dart';
import '../../features/dashboards/presentation/organization_dashboard_screen.dart';
import '../../features/dashboards/presentation/shelter_manager_dashboard_screen.dart';
import '../../features/dashboards/presentation/super_admin_dashboard_screen.dart';
import '../../features/map/presentation/service_map_screen.dart';
import '../../features/needs/presentation/need_detail_screen.dart';
import '../../features/needs/presentation/needs_list_screen.dart';
import '../../features/needs/presentation/register_need_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/opportunities/presentation/opportunities_screen.dart';
import '../../features/pdf_export/presentation/pdf_export_screen.dart';
import '../../features/pdf_export/services/pdf_report_service.dart';
import '../../features/qr/presentation/beneficiary_qr_screen.dart';
import '../../features/qr/presentation/qr_scanner_screen.dart';
import '../../features/service_requests/presentation/create_service_request_screen.dart';
import '../../features/service_requests/presentation/service_request_detail_screen.dart';
import '../../features/service_requests/presentation/service_requests_screen.dart';
import '../../shared/models/user_role.dart';
import '../../shared/widgets/app_shell.dart';
import '../auth/auth_state.dart';
import '../localization/app_localizations.dart';

/// Shared GoRouter configuration covering all role dashboards and all 13 features.
///
/// Route paths match Core Agent's `UserRole.dashboardPath` (`/dashboard/<segment>`).
final appRouterProvider = Provider<GoRouter>((ref) {
  final currentRole = ref.watch(currentRoleProvider);

  return GoRouter(
    initialLocation: currentRole.dashboardPath,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == '/' || path == '/dashboard') {
        return currentRole.dashboardPath;
      }

      // Enforce role matching on dashboard routes.
      final targetDashboardRole = UserRole.fromDashboardPath(path);
      if (targetDashboardRole != null && targetDashboardRole != currentRole) {
        return currentRole.dashboardPath;
      }

      // Enforce QR scanner access for authorized verification roles.
      if (path == '/qr/scan' && !currentRole.canScanBeneficiaryQr) {
        return currentRole.dashboardPath;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: UserRole.beneficiary.dashboardPath,
        builder: (context, state) => AccessBridgeShell(
          title: context.s.appTitle,
          currentTabIndex: 0,
          child: const BeneficiaryDashboardScreen(),
        ),
      ),
      GoRoute(
        path: UserRole.organizationManager.dashboardPath,
        builder: (context, state) => AccessBridgeShell(
          title: context.s.appTitle,
          currentTabIndex: 0,
          child: const OrganizationDashboardScreen(),
        ),
      ),
      GoRoute(
        path: UserRole.shelterManager.dashboardPath,
        builder: (context, state) => AccessBridgeShell(
          title: context.s.appTitle,
          currentTabIndex: 0,
          child: const ShelterManagerDashboardScreen(),
        ),
      ),
      GoRoute(
        path: UserRole.superAdmin.dashboardPath,
        builder: (context, state) => AccessBridgeShell(
          title: context.s.appTitle,
          currentTabIndex: 0,
          child: const SuperAdminDashboardScreen(),
        ),
      ),
      GoRoute(
        path: UserRole.fieldWorker.dashboardPath,
        builder: (context, state) => AccessBridgeShell(
          title: context.s.appTitle,
          currentTabIndex: 0,
          child: const FieldWorkerDashboardScreen(),
        ),
      ),
      GoRoute(
        path: '/register-beneficiary',
        builder: (context, state) => const BeneficiaryRegistrationScreen(),
      ),
      GoRoute(
        path: '/needs',
        builder: (context, state) => const NeedsListScreen(),
      ),
      GoRoute(
        path: '/needs/new',
        builder: (context, state) => const RegisterNeedScreen(),
      ),
      GoRoute(
        path: '/needs/:id',
        builder: (context, state) =>
            NeedDetailScreen(needId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/service-requests',
        builder: (context, state) => const ServiceRequestsScreen(),
      ),
      GoRoute(
        path: '/service-requests/new',
        builder: (context, state) => const CreateServiceRequestScreen(),
      ),
      GoRoute(
        path: '/service-requests/:id',
        builder: (context, state) => ServiceRequestDetailScreen(
          requestId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/aid-history',
        builder: (context, state) => const AidHistoryScreen(),
      ),
      GoRoute(
        path: '/complaints',
        builder: (context, state) => const ConfidentialComplaintsScreen(),
      ),
      GoRoute(
        path: '/opportunities',
        builder: (context, state) => const OpportunitiesScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/pdf-export',
        builder: (context, state) => PdfExportScreen(
          initialType: PdfReportType.fromWire(
            state.uri.queryParameters['type'],
          ),
        ),
      ),
      GoRoute(
        path: '/qr/my-code',
        builder: (context, state) => const BeneficiaryQrScreen(),
      ),
      GoRoute(
        path: '/qr/scan',
        builder: (context, state) => const QrScannerScreen(),
      ),
      GoRoute(
        path: '/map',
        builder: (context, state) => const ServiceMapScreen(),
      ),
    ],
  );
});
