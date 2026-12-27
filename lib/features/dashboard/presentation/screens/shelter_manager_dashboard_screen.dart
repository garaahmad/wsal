import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../widgets/dashboard_section_card.dart';

class ShelterManagerDashboardScreen extends ConsumerWidget {
  const ShelterManagerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));

    return RoleDashboardView(
      key: const Key('shelter_manager_dashboard'),
      role: UserRole.shelterManager,
      user: user,
      workspaceTitle: l10n.shelterManagerTitle,
      metrics: <DashboardMetricItem>[
        DashboardMetricItem(
          label: l10n.metricOccupancyRate,
          value: '82%',
          icon: Icons.pie_chart_outline_rounded,
        ),
        DashboardMetricItem(
          label: l10n.metricAvailableBeds,
          value: '36',
          icon: Icons.bed_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricIntakeQueue,
          value: '11',
          icon: Icons.groups_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricSupplyAlerts,
          value: '3',
          icon: Icons.inventory_2_outlined,
        ),
      ],
      actions: <DashboardActionItem>[
        DashboardActionItem(
          title: l10n.actionUpdateCapacity,
          subtitle: l10n.roleDescription(UserRole.shelterManager),
          icon: Icons.edit_location_alt_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionReviewIntakes,
          subtitle: l10n.metricIntakeQueue,
          icon: Icons.fact_check_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionSupplyInventory,
          subtitle: l10n.metricSupplyAlerts,
          icon: Icons.local_shipping_outlined,
        ),
      ],
    );
  }
}
