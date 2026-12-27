import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../shared/widgets/demo_mode_banner.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../shared/feature_providers.dart';
import '../../../shared/localization/feature_strings.dart';

/// Feature 1: Beneficiary Dashboard integrated into Core's [DashboardShell].
class BeneficiaryDashboardScreen extends ConsumerWidget {
  const BeneficiaryDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final authUser = ref.watch(authControllerProvider.select((st) => st.user));
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final dashboardAsync = ref.watch(beneficiaryDashboardProvider);

    return KeyedSubtree(
      key: const Key('beneficiary_dashboard'),
      child: dashboardAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(beneficiaryDashboardProvider),
        ),
        data: (result) {
          final data = result.data;
          final profile = data.profile;
          final displayName = (authUser?.fullName.isNotEmpty == true)
              ? authUser!.fullName
              : profile.fullName;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(beneficiaryDashboardProvider);
              await ref.read(notificationsInboxProvider.notifier).refresh();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                DemoModeBanner(
                  visible: result.isDemoFallback,
                  endpointNotice: result.notice,
                ),

                // Personal Profile & Unique Beneficiary Reference Card
                Card(
                  color: theme.colorScheme.primary,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.2,
                              ),
                              foregroundColor: Colors.white,
                              child: Text(
                                displayName.isNotEmpty
                                    ? displayName[0].toUpperCase()
                                    : 'B',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${authUser?.shelterName ?? profile.shelterName} • ${profile.householdSize} ${s.tr('members', 'أفراد')}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              key: const Key('beneficiary_qr_shortcut_btn'),
                              tooltip: s.tr(
                                'Show My QR Code',
                                'عرض رمز QR الخاص بي',
                              ),
                              onPressed: () =>
                                  context.push(RouteNames.beneficiaryQr),
                              icon: const Icon(Icons.qr_code_2_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.tr(
                                        'Beneficiary Reference Number',
                                        'الرقم المرجعي للمستفيد',
                                      ),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      profile.referenceNumber,
                                      key: const Key('beneficiary_ref_number'),
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: s.tr(
                                  'Copy reference',
                                  'نسخ الرقم المرجعي',
                                ),
                                color: Colors.white,
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: profile.referenceNumber,
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        s.tr(
                                          'Reference number copied',
                                          'تم نسخ الرقم المرجعي',
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 20),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // KPI Summary Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.38,
                  children: [
                    MetricTileCard(
                      label: s.tr('Registered Needs', 'الاحتياجات المسجلة'),
                      value: '${data.needs.length}',
                      icon: Icons.inventory_2_outlined,
                      onTap: () => context.push(RouteNames.needs),
                    ),
                    MetricTileCard(
                      label: s.tr('Open Requests', 'الطلبات المفتوحة'),
                      value: '${data.openRequests.length}',
                      icon: Icons.support_agent_outlined,
                      accentColor: const Color(0xFF1565C0),
                      onTap: () => context.push(RouteNames.serviceRequests),
                    ),
                    MetricTileCard(
                      label: s.tr('Aid Received', 'المساعدات المستلمة'),
                      value: '${data.aidHistory.length}',
                      icon: Icons.volunteer_activism_outlined,
                      accentColor: const Color(0xFF1E7E4E),
                      onTap: () => context.push(RouteNames.aidHistory),
                    ),
                    MetricTileCard(
                      label: s.tr('Unread Notifications', 'إشعارات غير مقروءة'),
                      value: '$unreadCount',
                      icon: Icons.notifications_active_outlined,
                      accentColor: const Color(0xFFD97706),
                      onTap: () => context.go(RouteNames.notifications),
                    ),
                  ],
                ),

                // Quick Actions
                SectionHeader(title: s.tr('Quick Actions', 'إجراءات سريعة')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      key: const Key('quick_register_family'),
                      avatar: const Icon(Icons.how_to_reg_outlined, size: 18),
                      label: Text(s.tr('Family Registration', 'تسجيل الأسرة')),
                      onPressed: () =>
                          context.push(RouteNames.beneficiaryRegistration),
                    ),
                    ActionChip(
                      key: const Key('quick_register_need'),
                      avatar: const Icon(Icons.add_box_outlined, size: 18),
                      label: Text(s.tr('Register Need', 'تسجيل احتياج')),
                      onPressed: () => context.push(RouteNames.registerNeed),
                    ),
                    ActionChip(
                      key: const Key('quick_request_service'),
                      avatar: const Icon(
                        Icons.medical_services_outlined,
                        size: 18,
                      ),
                      label: Text(s.tr('Request Service', 'طلب خدمة')),
                      onPressed: () =>
                          context.push(RouteNames.createServiceRequest),
                    ),
                    ActionChip(
                      key: const Key('quick_confidential_complaint'),
                      avatar: const Icon(Icons.privacy_tip_outlined, size: 18),
                      label: Text(s.tr('Confidential Complaint', 'شكوى سرية')),
                      onPressed: () => context.push(RouteNames.complaints),
                    ),
                    ActionChip(
                      key: const Key('quick_opportunities'),
                      avatar: const Icon(
                        Icons.workspace_premium_outlined,
                        size: 18,
                      ),
                      label: Text(s.opportunities),
                      onPressed: () => context.push(RouteNames.opportunities),
                    ),
                    ActionChip(
                      key: const Key('quick_pdf_export'),
                      avatar: const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                      ),
                      label: Text(s.pdfExport),
                      onPressed: () => context.push(RouteNames.pdfExport),
                    ),
                    ActionChip(
                      key: const Key('quick_service_map'),
                      avatar: const Icon(Icons.map_outlined, size: 18),
                      label: Text(s.map),
                      onPressed: () => context.push(RouteNames.serviceMap),
                    ),
                  ],
                ),

                // Registered Needs Section
                SectionHeader(
                  title: s.tr('Registered Needs', 'الاحتياجات المسجلة'),
                  actionLabel: s.viewAll,
                  onAction: () => context.push(RouteNames.needs),
                ),
                if (data.needs.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(s.noData),
                    ),
                  )
                else
                  ...data.needs.take(3).map(
                    (need) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          onTap: () =>
                              context.push('${RouteNames.needs}/${need.id}'),
                          title: Text(
                            s.tr(need.category.labelEn, need.category.labelAr),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  need.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusBadge.fromRequestStatus(
                                      context,
                                      need.status,
                                    ),
                                    StatusBadge.fromUrgency(
                                      context,
                                      need.urgency,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                        ),
                      ),
                    ),
                  ),

                // Open Service Requests & Status
                SectionHeader(
                  title: s.tr(
                    'Open Requests & Status',
                    'الطلبات المفتوحة وحالتها',
                  ),
                  actionLabel: s.viewAll,
                  onAction: () => context.push(RouteNames.serviceRequests),
                ),
                if (data.openRequests.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        s.tr(
                          'No open service requests.',
                          'لا توجد طلبات خدمة مفتوحة.',
                        ),
                      ),
                    ),
                  )
                else
                  ...data.openRequests.take(3).map(
                    (req) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          onTap: () => context.push(
                            '${RouteNames.serviceRequests}/${req.id}',
                          ),
                          title: Text(
                            req.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${s.tr(req.category.labelEn, req.category.labelAr)} • ${req.referenceCode}',
                                ),
                                const SizedBox(height: 6),
                                StatusBadge.fromRequestStatus(
                                  context,
                                  req.status,
                                ),
                              ],
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                        ),
                      ),
                    ),
                  ),

                // Aid History Preview
                SectionHeader(
                  title: s.aidHistory,
                  actionLabel: s.viewAll,
                  onAction: () => context.push(RouteNames.aidHistory),
                ),
                ...data.aidHistory.take(2).map(
                  (aid) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.check_circle_outline),
                        ),
                        title: Text(
                          aid.aidType,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${aid.organizationName} • ${DateFormat.yMMMd().format(aid.distributedAt)}',
                        ),
                        trailing: aid.verifiedByQr
                            ? const Icon(Icons.qr_code_2_rounded, size: 20)
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
