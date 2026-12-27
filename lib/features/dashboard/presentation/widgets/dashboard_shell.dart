import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/models/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../shared/extensions/user_role_permissions.dart';
import '../../../shared/localization/feature_strings.dart';

/// Authenticated navigation shell adapting destinations, drawer shortcuts, and
/// headers to the active role while preserving all Core shell contracts.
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

  void _navigateFromDrawer(BuildContext context, String route) {
    Navigator.of(context).pop();
    context.push(route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = context.s;
    final theme = Theme.of(context);
    final user = ref.watch(authControllerProvider.select((st) => st.user));
    final role = user?.role;
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final selectedIndex = _selectedIndex();

    return Scaffold(
      appBar: AppBar(
        title: Text(_titleForLocation(l10n, role)),
        actions: <Widget>[
          if (user != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Center(
                child: RoleBadge(role: user.role, compact: true),
              ),
            ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: Colors.white,
                  child: Text(user?.initials ?? 'AB'),
                ),
                title: Text(
                  user?.fullName ?? l10n.appName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  role != null ? l10n.roleLabel(role) : l10n.appName,
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.how_to_reg_outlined),
                title: Text(s.registration),
                onTap: () => _navigateFromDrawer(
                  context,
                  RouteNames.beneficiaryRegistration,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(s.needs),
                onTap: () => _navigateFromDrawer(context, RouteNames.needs),
              ),
              ListTile(
                leading: const Icon(Icons.support_agent_outlined),
                title: Text(s.requests),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.serviceRequests),
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: Text(s.aidHistory),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.aidHistory),
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: Text(s.complaints),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.complaints),
              ),
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(s.opportunities),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.opportunities),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(s.pdfExport),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.pdfExport),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_2_rounded),
                title: Text(s.qrCode),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.beneficiaryQr),
              ),
              if (role?.canScanBeneficiaryQr == true)
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded),
                  title: Text(s.qrScanner),
                  onTap: () =>
                      _navigateFromDrawer(context, RouteNames.qrScanner),
                ),
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: Text(s.map),
                onTap: () =>
                    _navigateFromDrawer(context, RouteNames.serviceMap),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        key: const Key('authenticated_navigation_bar'),
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) =>
            _onDestinationSelected(context, index, role),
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
