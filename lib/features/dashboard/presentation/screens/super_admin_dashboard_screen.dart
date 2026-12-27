import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../widgets/dashboard_section_card.dart';

class SuperAdminDashboardScreen extends ConsumerWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));

    return RoleDashboardView(
      key: const Key('super_admin_dashboard'),
      role: UserRole.superAdmin,
      user: user,
      workspaceTitle: l10n.superAdminTitle,
      metrics: <DashboardMetricItem>[
        DashboardMetricItem(
          label: l10n.metricActiveOrgs,
          value: '24',
          icon: Icons.business_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricActiveShelters,
          value: '68',
          icon: Icons.night_shelter_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricPendingApprovals,
          value: '7',
          icon: Icons.approval_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricSystemHealth,
          value: '99.9%',
          icon: Icons.monitor_heart_outlined,
        ),
      ],
      actions: <DashboardActionItem>[
        DashboardActionItem(
          title: l10n.actionManageRoles,
          subtitle: l10n.roleDescription(UserRole.superAdmin),
          icon: Icons.admin_panel_settings_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionAuditLogs,
          subtitle: l10n.backendAuthorizationBanner,
          icon: Icons.policy_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionOrgRegistry,
          subtitle: l10n.metricActiveOrgs,
          icon: Icons.account_balance_outlined,
        ),
      ],
    );
  }
}
