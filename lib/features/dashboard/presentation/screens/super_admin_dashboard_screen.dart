import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../shared/data/access_bridge_repository.dart';
import '../../../../shared/models/feature_models.dart';
import '../../../../shared/widgets/demo_mode_banner.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../shared/feature_providers.dart';
import '../../../shared/localization/feature_strings.dart';

/// Feature 8: Super Admin Dashboard integrated into Core's [DashboardShell].
class SuperAdminDashboardScreen extends ConsumerWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final adminAsync = ref.watch(superAdminDashboardProvider);

    return KeyedSubtree(
      key: const Key('super_admin_dashboard'),
      child: adminAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(superAdminDashboardProvider),
        ),
        data: (result) {
          final data = result.data;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(superAdminDashboardProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                DemoModeBanner(
                  visible: result.isDemoFallback,
                  endpointNotice: result.notice,
                ),

                // Global Statistics
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.45,
                  children: [
                    MetricTileCard(
                      label: s.tr('Beneficiaries', 'المستفيدون'),
                      value: '${data.totalBeneficiaries}',
                      icon: Icons.groups_rounded,
                    ),
                    MetricTileCard(
                      label: s.tr('Organizations', 'المنظمات'),
                      value: '${data.totalOrganizations}',
                      icon: Icons.business_outlined,
                      accentColor: const Color(0xFF1565C0),
                    ),
                    MetricTileCard(
                      label: s.tr('Active Shelters', 'مراكز الإيواء'),
                      value: '${data.totalShelters}',
                      icon: Icons.home_work_outlined,
                      accentColor: const Color(0xFF1E7E4E),
                    ),
                    MetricTileCard(
                      label: s.tr('Global Coverage', 'نسبة التغطية العامة'),
                      value: '${data.coverageRatePercent}%',
                      icon: Icons.pie_chart_outline_rounded,
                      accentColor: const Color(0xFFD97706),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Authorized Oversight Quick Link (Super Admin Only)
                Card(
                  color: theme.colorScheme.secondaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.shield_outlined),
                    title: Text(
                      s.tr(
                        'Authorized Confidential Complaints Queue',
                        'قائمة الشكاوى السرية (صلاحية المشرف العام فقط)',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      s.tr(
                        'Review anonymized safeguarding complaints without reporter identities.',
                        'مراجعة الشكاوى المجهولة دون أي بيانات تعريفية للمبلّغ.',
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(RouteNames.complaints),
                  ),
                ),

                // Field Visit Approvals
                SectionHeader(
                  title: s.tr(
                    'Field Visit Approvals',
                    'الموافقات على الزيارات الميدانية',
                  ),
                ),
                ...data.pendingFieldVisits.map(
                  (visit) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${visit.organizationName} → ${visit.shelterName}',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                StatusBadge.fromFieldVisitStatus(
                                  context,
                                  visit.status,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(visit.purpose),
                            const SizedBox(height: 4),
                            Text(
                              '${DateFormat.yMMMd().format(visit.requestedDate)} • ${visit.teamSize} ${s.tr('team members', 'أعضاء فريق')}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (visit.status == FieldVisitStatus.pending) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () async {
                                        await ref
                                            .read(
                                              accessBridgeRepositoryProvider,
                                            )
                                            .decideFieldVisit(
                                              visitId: visit.id,
                                              approve: false,
                                              note: 'Reschedule requested',
                                            );
                                        ref.invalidate(
                                          superAdminDashboardProvider,
                                        );
                                        ref.invalidate(
                                          shelterManagerDashboardProvider,
                                        );
                                      },
                                      child: Text(s.tr('Reject', 'رفض')),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: () async {
                                        await ref
                                            .read(
                                              accessBridgeRepositoryProvider,
                                            )
                                            .decideFieldVisit(
                                              visitId: visit.id,
                                              approve: true,
                                              note: 'Approved by Super Admin',
                                            );
                                        ref.invalidate(
                                          superAdminDashboardProvider,
                                        );
                                        ref.invalidate(
                                          shelterManagerDashboardProvider,
                                        );
                                      },
                                      child: Text(s.tr('Approve', 'اعتماد')),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Coverage Gaps
                SectionHeader(
                  title: s.tr('Coverage Gaps', 'فجوات التغطية الإنسانية'),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: data.coverageGaps.map((gap) {
                        final pct = (gap.gapPercent * 100).round();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${gap.category} — ${gap.shelterName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${gap.unmetCount}/${gap.totalDemand} ($pct% ${s.tr('unmet', 'غير مغطى')})',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme.colorScheme.error,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: gap.gapPercent,
                                color: theme.colorScheme.error,
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),

                // Organizations Management
                SectionHeader(title: s.tr('Organizations', 'إدارة المنظمات')),
                ...data.organizations.map(
                  (org) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          org.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${org.sector} • ${org.activeCases} ${s.tr('active cases', 'حالة نشطة')}',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            final next = org.status == 'approved'
                                ? 'suspended'
                                : 'approved';
                            await ref
                                .read(accessBridgeRepositoryProvider)
                                .updateOrganizationStatus(
                                  organizationId: org.id,
                                  status: next,
                                );
                            ref.invalidate(superAdminDashboardProvider);
                          },
                          child: Text(
                            org.status == 'approved'
                                ? s.tr('Approved', 'معتمدة')
                                : s.tr('Approve', 'اعتماد'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Shelters Management
                SectionHeader(title: s.tr('Shelters', 'مراكز الإيواء')),
                ...data.shelters.map(
                  (sh) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.home_work_outlined),
                        title: Text(
                          sh.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${sh.region} • ${sh.registeredFamiliesCount}/${sh.capacityFamilies} ${s.tr('families', 'أسرة')}',
                        ),
                        trailing: Text('${(sh.occupancyRatio * 100).round()}%'),
                      ),
                    ),
                  ),
                ),

                // Users Management
                SectionHeader(
                  title: s.tr('Users & Roles', 'المستخدمون والصلاحيات'),
                ),
                ...data.users.map(
                  (u) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: SwitchListTile(
                        value: u.isVerified,
                        onChanged: (verified) async {
                          await ref
                              .read(accessBridgeRepositoryProvider)
                              .toggleUserVerification(u.id, verified);
                          ref.invalidate(superAdminDashboardProvider);
                        },
                        title: Text(
                          u.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${s.roleLabel(u.roleWire)} • ${u.affiliation}',
                        ),
                      ),
                    ),
                  ),
                ),

                // System Activity Audit Log
                SectionHeader(title: s.tr('System Activity', 'سجل نشاط النظام')),
                ...data.recentActivity.map(
                  (act) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.history_toggle_off_rounded),
                        title: Text(act.action),
                        subtitle: Text('${act.actor} • ${act.target}'),
                        trailing: Text(
                          DateFormat.Hm().format(act.timestamp),
                          style: theme.textTheme.labelSmall,
                        ),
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
