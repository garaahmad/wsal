import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../auth/presentation/providers/auth_controller.dart';

/// Shown when an authenticated user attempts to navigate to a role route they
/// do not own.
class AccessDeniedScreen extends ConsumerWidget {
  const AccessDeniedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final role = ref.watch(authControllerProvider.select((s) => s.role));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.accessDeniedTitle)),
      body: SafeArea(
        child: AppErrorState(
          key: const Key('access_denied_view'),
          icon: Icons.lock_person_outlined,
          title: l10n.accessDeniedTitle,
          message: l10n.accessDeniedSubtitle,
          retryLabel: l10n.returnToDashboard,
          onRetry: () {
            if (role != null) {
              context.go(RouteNames.dashboardForRole(role));
            } else {
              context.go(RouteNames.login);
            }
          },
        ),
      ),
    );
  }
}
