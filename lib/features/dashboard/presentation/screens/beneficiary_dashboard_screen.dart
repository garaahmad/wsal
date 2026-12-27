import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../widgets/dashboard_section_card.dart';

class BeneficiaryDashboardScreen extends ConsumerWidget {
  const BeneficiaryDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));

    return RoleDashboardView(
      key: const Key('beneficiary_dashboard'),
      role: UserRole.beneficiary,
      user: user,
      workspaceTitle: l10n.beneficiaryTitle,
      metrics: <DashboardMetricItem>[
        DashboardMetricItem(
          label: l10n.metricActiveRequests,
          value: '2',
          icon: Icons.support_agent_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricScheduledPickups,
          value: '1',
          icon: Icons.event_available_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricAvailableServices,
          value: '6',
          icon: Icons.medical_services_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricUnreadUpdates,
          value: '2',
          icon: Icons.mark_chat_unread_outlined,
        ),
      ],
      actions: <DashboardActionItem>[
        DashboardActionItem(
          title: l10n.actionRequestSupport,
          subtitle: l10n.roleDescription(UserRole.beneficiary),
          icon: Icons.add_circle_outline_rounded,
        ),
        DashboardActionItem(
          title: l10n.actionFindShelter,
          subtitle: l10n.metricAvailableServices,
          icon: Icons.location_on_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionTrackStatus,
          subtitle: l10n.metricActiveRequests,
          icon: Icons.track_changes_outlined,
        ),
      ],
    );
  }
}
