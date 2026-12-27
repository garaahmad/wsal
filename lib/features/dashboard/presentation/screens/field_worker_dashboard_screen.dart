import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../widgets/dashboard_section_card.dart';

class FieldWorkerDashboardScreen extends ConsumerWidget {
  const FieldWorkerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));

    return RoleDashboardView(
      key: const Key('field_worker_dashboard'),
      role: UserRole.fieldWorker,
      user: user,
      workspaceTitle: l10n.fieldWorkerTitle,
      metrics: <DashboardMetricItem>[
        DashboardMetricItem(
          label: l10n.metricAssignedCases,
          value: '18',
          icon: Icons.assignment_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricCompletedVisits,
          value: '12',
          icon: Icons.task_alt_rounded,
        ),
        DashboardMetricItem(
          label: l10n.metricPendingSync,
          value: '2',
          icon: Icons.sync_outlined,
        ),
        DashboardMetricItem(
          label: l10n.metricNearbyShelters,
          value: '4',
          icon: Icons.map_outlined,
        ),
      ],
      actions: <DashboardActionItem>[
        DashboardActionItem(
          title: l10n.actionRegisterBeneficiary,
          subtitle: l10n.roleDescription(UserRole.fieldWorker),
          icon: Icons.person_add_alt_1_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionLogDelivery,
          subtitle: l10n.metricCompletedVisits,
          icon: Icons.inventory_outlined,
        ),
        DashboardActionItem(
          title: l10n.actionFieldChecklist,
          subtitle: l10n.metricAssignedCases,
          icon: Icons.checklist_rounded,
        ),
      ],
    );
  }
}
