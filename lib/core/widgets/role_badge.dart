import 'package:material_ui/material_ui.dart';

import '../../shared/models/user_role.dart';
import '../localization/app_localizations.dart';
import '../theme/app_colors.dart';

/// Semantic badge identifying a user's AccessBridge role.
class RoleBadge extends StatelessWidget {
  const RoleBadge({
    required this.role,
    this.compact = false,
    super.key,
  });

  final UserRole role;
  final bool compact;

  static IconData iconForRole(UserRole role) {
    return switch (role) {
      UserRole.superAdmin => Icons.admin_panel_settings_outlined,
      UserRole.shelterManager => Icons.night_shelter_outlined,
      UserRole.organizationManager => Icons.business_outlined,
      UserRole.fieldWorker => Icons.volunteer_activism_outlined,
      UserRole.beneficiary => Icons.person_outline_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = AppColors.roleAccent(role);

    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            iconForRole(role),
            size: compact ? 14 : 16,
            color: accent,
          ),
          const SizedBox(width: 6),
          Text(
            l10n.roleLabel(role),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
