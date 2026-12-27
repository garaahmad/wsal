import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/locale_provider.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/providers/app_providers.dart';
import '../../../auth/presentation/providers/auth_controller.dart';

/// Application settings: EN/AR language switcher, Material 3 theme mode, and
/// non-sensitive security/environment diagnostics.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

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
    final currentLocale = ref.watch(localeProvider);
    final currentThemeMode = ref.watch(themeModeProvider);
    final config = ref.watch(appConfigProvider);
    final authState = ref.watch(authControllerProvider);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 28),
      children: <Widget>[
        Text(
          l10n.preferencesSection,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(l10n.languageSetting, style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                l10n.languageSubtitle,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  key: const Key('settings_language_selector'),
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'en',
                      label: Text('English (LTR)'),
                      icon: Icon(Icons.translate_rounded),
                    ),
                    ButtonSegment<String>(
                      value: 'ar',
                      label: Text('العربية (RTL)'),
                      icon: Icon(Icons.language_rounded),
                    ),
                  ],
                  selected: <String>{currentLocale.languageCode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(localeProvider.notifier)
                          .setLocale(Locale(selection.first));
                    }
                  },
                ),
              ),
              const Divider(height: 28),
              Text(l10n.themeSetting, style: theme.textTheme.titleSmall),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  key: const Key('settings_theme_selector'),
                  segments: <ButtonSegment<ThemeMode>>[
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      label: Text(l10n.themeSystem),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text(l10n.themeLight),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text(l10n.themeDark),
                    ),
                  ],
                  selected: <ThemeMode>{currentThemeMode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(selection.first);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          l10n.securitySection,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.dns_outlined),
                title: Text(l10n.environmentLabel),
                trailing: Text(
                  config.environment.name.toUpperCase(),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_done_outlined),
                title: Text(l10n.apiConfigStatusLabel),
                trailing: Text(
                  config.isConfigured
                      ? l10n.apiConfigured
                      : l10n.apiNotConfigured,
                  style: theme.textTheme.labelMedium,
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.enhanced_encryption_outlined),
                title: Text(l10n.secureStorageStatusLabel),
                subtitle: Text(l10n.secureStorageEncrypted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          key: const Key('settings_sign_out_button'),
          label: l10n.signOut,
          icon: Icons.logout_rounded,
          variant: AppButtonVariant.outlined,
          isLoading: authState.isSubmitting,
          onPressed: () => _confirmSignOut(context, ref),
        ),
      ],
    );
  }
}
