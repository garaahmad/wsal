import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/models/user_role.dart';

/// Descriptor for a single KPI tile on a role dashboard.
class DashboardMetricItem {
  const DashboardMetricItem({
    required this.label,
    required this.value,
    required this.icon,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? subtitle;
}

/// Descriptor for a role-scoped quick action item.
class DashboardActionItem {
  const DashboardActionItem({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;
}

/// Reusable, role-consistent dashboard composition layout.
class RoleDashboardView extends StatelessWidget {
  const RoleDashboardView({
    required this.role,
    required this.user,
    required this.workspaceTitle,
    required this.metrics,
    required this.actions,
    super.key,
  });

  final UserRole role;
  final UserModel? user;
  final String workspaceTitle;
  final List<DashboardMetricItem> metrics;
  final List<DashboardActionItem> actions;

  void _showActionInfo(BuildContext context, DashboardActionItem item) {
    final l10n = context.l10n;
    AppDialog.showInfo(
      context,
      title: item.title,
      message: '${item.subtitle}\n\n${l10n.featureReadyNotice}',
      icon: item.icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final accent = AppColors.roleAccent(role);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 28),
      children: <Widget>[
        AppCard(
          backgroundColor: accent.withValues(alpha: 0.08),
          borderColor: accent.withValues(alpha: 0.25),
          padding: const EdgeInsetsDirectional.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              RoleBadge(role: role),
              const SizedBox(height: 12),
              Text(
                user != null
                    ? l10n.welcomeGreeting(user!.fullName)
                    : workspaceTitle,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.roleDescription(role),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          l10n.operationalOverview,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth >= 640 ? 4 : 2;
            const spacing = 12.0;
            final tileWidth =
                (constraints.maxWidth - spacing * (crossAxisCount - 1)) /
                    crossAxisCount;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: metrics
                  .map(
                    (metric) => SizedBox(
                      width: tileWidth,
                      child: AppStatCard(
                        label: metric.label,
                        value: metric.value,
                        icon: metric.icon,
                        subtitle: metric.subtitle,
                        accentColor: accent,
                      ),
                    ),
                  )
                  .toList(growable: false),
            );
          },
        ),
        const SizedBox(height: 22),
        Text(
          l10n.quickActions,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        ...actions.map(
          (action) => Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(action.icon, color: accent),
                ),
                title: Text(action.title, style: theme.textTheme.titleSmall),
                subtitle: Text(
                  action.subtitle,
                  style: theme.textTheme.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showActionInfo(context, action),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          backgroundColor: theme.colorScheme.surfaceContainer,
          padding: const EdgeInsetsDirectional.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.verified_user_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.backendAuthorizationBanner,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
