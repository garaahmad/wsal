import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../widgets/dashboard_section_card.dart';

class OrganizationManagerDashboardScreen extends ConsumerWidget {
  const OrganizationManagerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));

    return RoleDashboardView(
      key: const Key('organization_manager_dashboard'),
      role: UserRole.organizationManager,
      user: user,
      workspaceTitle: l10n.orgManagerTitle,
      metrics: <DashboardMetricItem>[
        DashboardMetricItem(
          label: l10n.metricActivePrograms,
          value: '9',
          icon: Icons.workspaces_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricDeployedWorkers,
          value: '42',
          icon: Icons.badge_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricAidPackages,
          value: '1,240',
          icon: Icons.volunteer_activism_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricPartnerShelters,
          value: '14',
          icon: Icons.handshake_outlined,
        ),
      ],
      actions: <DashboardActionItem>[
        DashboardActionItem(
          title: l10n.actionCoordinateAid,
          subtitle: l10n.roleDescription(UserRole.organizationManager),
          icon: Icons.hub_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionAssignTeams,
          subtitle: l10n.metricDeployedWorkers,
          icon: Icons.assignment_ind_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionProgramReports,
          subtitle: l10n.metricActivePrograms,
          icon: Icons.analytics_outlined,
        ),
      ],
    );
  }
}
