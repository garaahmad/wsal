import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../auth/presentation/providers/auth_controller.dart';

/// User profile overview displaying account metadata, role, and sign-out action.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await AppDialog.showConfirmation(
      context,
      title: l10n.signOutConfirmTitle,
      message: l10n.signOutConfirmBody,
      confirmLabel: l10n.signOut,
      isDestructive: true,
      icon: Icons.logout_rounded,
    );
    if (confirmed) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;

    if (user == null) {
      return AppEmptyState(
        title: l10n.noDataAvailable,
        subtitle: l10n.signInSubtitle,
      );
    }

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 28),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsetsDirectional.all(20),
          child: Column(
            children: <Widget>[
              CircleAvatar(
                radius: 34,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  user.initials,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                user.fullName,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                user.email,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              RoleBadge(role: user.role),
              const SizedBox(height: 8),
              Text(
                l10n.roleDescription(user.role),
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.accountDetails,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              _ProfileInfoRow(
                icon: Icons.badge_outlined,
                label: l10n.memberRoleLabel,
                value: l10n.roleLabel(user.role),
              ),
              const Divider(height: 20),
              _ProfileInfoRow(
                icon: Icons.phone_outlined,
                label: l10n.phoneLabel,
                value: user.phone ?? l10n.notProvided,
              ),
              const Divider(height: 20),
              _ProfileInfoRow(
                icon: Icons.business_outlined,
                label: l10n.organizationLabel,
                value: user.organizationName ?? l10n.notProvided,
              ),
              const Divider(height: 20),
              _ProfileInfoRow(
                icon: Icons.night_shelter_outlined,
                label: l10n.shelterLabel,
                value: user.shelterName ?? l10n.notProvided,
              ),
              const Divider(height: 20),
              _ProfileInfoRow(
                icon: user.isVerified
                    ? Icons.verified_outlined
                    : Icons.hourglass_top_rounded,
                label: l10n.verificationStatusLabel,
                value: user.isVerified
                    ? l10n.verified
                    : l10n.pendingVerification,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(l10n.navSettings),
            subtitle: Text(l10n.languageSubtitle),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.go(RouteNames.settings),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          key: const Key('profile_sign_out_button'),
          label: l10n.signOut,
          icon: Icons.logout_rounded,
          variant: AppButtonVariant.danger,
          isLoading: authState.isSubmitting,
          onPressed: () => _confirmSignOut(context, ref),
        ),
      ],
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: theme.textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}
