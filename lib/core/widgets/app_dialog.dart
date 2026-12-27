import 'package:material_ui/material_ui.dart';

import '../localization/app_localizations.dart';

/// Reusable Material 3 dialog helpers.
abstract final class AppDialog {
  static Future<bool> showConfirmation(
    BuildContext context, {
    required String title,
    required String message,
    String? confirmLabel,
    String? cancelLabel,
    bool isDestructive = false,
    IconData? icon,
  }) async {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: icon != null
              ? Icon(
                  icon,
                  color: isDestructive
                      ? colorScheme.error
                      : colorScheme.primary,
                )
              : null,
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancelLabel ?? l10n.cancel),
            ),
            FilledButton(
              style: isDestructive
                  ? FilledButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                    )
                  : null,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel ?? l10n.confirm),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
  }

  static Future<void> showInfo(
    BuildContext context, {
    required String title,
    required String message,
    String? buttonLabel,
    IconData? icon,
  }) {
    final l10n = context.l10n;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: icon != null ? Icon(icon) : null,
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(buttonLabel ?? l10n.close),
            ),
          ],
        );
      },
    );
  }
}
