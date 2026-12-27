import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_state.dart';
import '../../core/localization/app_localizations.dart';
import '../../features/shared/feature_providers.dart';
import '../models/user_role.dart';

/// Mobile-first role-aware navigation shell shared by the role dashboards.
class AccessBridgeShell extends ConsumerWidget {
  const AccessBridgeShell({
    super.key,
    required this.title,
    required this.currentTabIndex,
    required this.child,
  });

  final String title;
  final int currentTabIndex;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final session = ref.watch(authSessionProvider);
    final role = session.role;
    final unreadCount = ref.watch(unreadNotificationsCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            Text(
              s.roleLabel(role.wireValue),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('shell_language_toggle'),
            onPressed: () => ref.read(localeProvider.notifier).toggleLocale(),
            child: Text(s.switchLanguage),
          ),
          IconButton(
            key: const Key('shell_notifications_btn'),
            tooltip: s.notifications,
            onPressed: () => context.push('/notifications'),
            icon: Badge.count(
              count: unreadCount,
              isLabelVisible: unreadCount > 0,
              child: const Icon(Icons.notifications_outlined),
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
                  child: Text(session.user?.initials ?? 'AB'),
                ),
                title: Text(
                  session.user?.fullName ?? s.appTitle,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(s.roleLabel(role.wireValue)),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.how_to_reg_outlined),
                title: Text(s.tr('Beneficiary Registration', 'تسجيل مستفيد')),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/register-beneficiary');
                },
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(s.needs),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/needs');
                },
              ),
              ListTile(
                leading: const Icon(Icons.support_agent_outlined),
                title: Text(s.requests),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/service-requests');
                },
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: Text(s.aidHistory),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/aid-history');
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: Text(s.complaints),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/complaints');
                },
              ),
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(s.opportunities),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/opportunities');
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(s.pdfExport),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/pdf-export');
                },
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_2_rounded),
                title: Text(s.qrCode),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/qr/my-code');
                },
              ),
              if (role.canScanBeneficiaryQr)
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded),
                  title: Text(s.qrScanner),
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push('/qr/scan');
                  },
                ),
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: Text(s.map),
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/map');
                },
              ),
              if (session.isPreviewSession) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Text(
                    s.roleSwitcher,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ...UserRole.values.map(
                  (r) => ListTile(
                    selected: r == role,
                    leading: Icon(
                      r == role
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                    ),
                    title: Text(s.roleLabel(r.wireValue)),
                    onTap: () {
                      Navigator.of(context).pop();
                      ref
                          .read(authSessionProvider.notifier)
                          .switchPreviewRole(r);
                      context.go(r.dashboardPath);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTabIndex,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.go(role.dashboardPath);
            case 1:
              context.push('/needs');
            case 2:
              context.push('/service-requests');
            case 3:
              context.push('/map');
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: s.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2_rounded),
            label: s.needs,
          ),
          NavigationDestination(
            icon: const Icon(Icons.support_agent_outlined),
            selectedIcon: const Icon(Icons.support_agent_rounded),
            label: s.requests,
          ),
          NavigationDestination(
            icon: const Icon(Icons.map_outlined),
            selectedIcon: const Icon(Icons.map_rounded),
            label: s.map,
          ),
        ],
      ),
    );
  }
}
