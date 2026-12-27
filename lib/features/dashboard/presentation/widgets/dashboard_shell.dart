import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';

/// Authenticated navigation shell adapting destinations and headers to the active role.
class DashboardShell extends ConsumerWidget {
  const DashboardShell({
    required this.location,
    required this.child,
    super.key,
  });

  final String location;
  final Widget child;

  int _selectedIndex() {
    if (location.startsWith(RouteNames.notifications)) return 1;
    if (location.startsWith(RouteNames.profile)) return 2;
    if (location.startsWith(RouteNames.settings)) return 3;
    return 0;
  }

  String _titleForLocation(AppLocalizations l10n, UserRole? role) {
    if (location.startsWith(RouteNames.notifications)) {
      return l10n.navNotifications;
    }
    if (location.startsWith(RouteNames.profile)) {
      return l10n.navProfile;
    }
    if (location.startsWith(RouteNames.settings)) {
      return l10n.navSettings;
    }
    return switch (role) {
      UserRole.superAdmin => l10n.superAdminTitle,
      UserRole.shelterManager => l10n.shelterManagerTitle,
      UserRole.organizationManager => l10n.orgManagerTitle,
      UserRole.fieldWorker => l10n.fieldWorkerTitle,
      UserRole.beneficiary => l10n.beneficiaryTitle,
      null => l10n.appName,
    };
  }

  void _onDestinationSelected(
    BuildContext context,
    int index,
    UserRole? role,
  ) {
    switch (index) {
      case 0:
        if (role != null) {
          context.go(RouteNames.dashboardForRole(role));
        }
      case 1:
        context.go(RouteNames.notifications);
      case 2:
        context.go(RouteNames.profile);
      case 3:
        context.go(RouteNames.settings);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final selectedIndex = _selectedIndex();

    return Scaffold(
      appBar: AppBar(
        title: Text(_titleForLocation(l10n, user?.role)),
        actions: <Widget>[
          IconButton(
            key: const Key('open_smart_tools_button'),
            tooltip: l10n.isArabic ? 'الأدوات الذكية' : 'Smart Tools',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => context.push(RouteNames.smartHub),
          ),
          if (user != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Center(
                child: RoleBadge(role: user.role, compact: true),
              ),
            ),
        ],
      ),
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        key: const Key('authenticated_navigation_bar'),
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) =>
            _onDestinationSelected(context, index, user?.role),
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: Icon(
              user != null
                  ? RoleBadge.iconForRole(user.role)
                  : Icons.dashboard_outlined,
            ),
            selectedIcon: Icon(
              user != null
                  ? RoleBadge.iconForRole(user.role)
                  : Icons.dashboard_rounded,
            ),
            label: l10n.navDashboard,
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_rounded),
            ),
            label: l10n.navNotifications,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: l10n.navProfile,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: l10n.navSettings,
          ),
        ],
      ),
    );
  }
}
