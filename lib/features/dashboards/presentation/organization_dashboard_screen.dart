import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../shared/feature_providers.dart';

/// Feature 6: Organization Dashboard
///
/// Covers incoming referrals, uncovered needs, available services,
/// aid distribution logging, coverage statistics, and organization profile.
class OrganizationDashboardScreen extends ConsumerWidget {
  const OrganizationDashboardScreen({super.key});

  Future<void> _showRecordAidDialog(BuildContext context, WidgetRef ref) async {
    final s = context.s;
    final refCtrl = TextEditingController(text: 'AB-2026-04829');
    final aidTypeCtrl = TextEditingController();
    final qtyCtrl = TextEditingController();
    final shelterCtrl = TextEditingController(
      text: 'Al-Amal Community Shelter (North)',
    );
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Record Aid Distribution', 'تسجيل توزيع مساعدة')),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: refCtrl,
                  decoration: InputDecoration(
                    labelText: s.tr('Beneficiary Reference *', 'رقم المستفيد *'),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? s.requiredField : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: aidTypeCtrl,
                  decoration: InputDecoration(
                    labelText: s.tr('Aid Type *', 'نوع المساعدة *'),
                    hintText: s.tr('e.g., Medical Pack', 'مثال: طرد طبي'),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? s.requiredField : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: qtyCtrl,
                  decoration: InputDecoration(
                    labelText: s.tr('Quantity / Package *', 'الكمية / العبوة *'),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? s.requiredField : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: shelterCtrl,
                  decoration: InputDecoration(
                    labelText: s.tr('Distribution Shelter *', 'مركز التوزيع *'),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? s.requiredField : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              Navigator.of(ctx).pop(true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref
            .read(accessBridgeRepositoryProvider)
            .recordAidDistribution(
              beneficiaryRef: refCtrl.text.trim(),
              aidType: aidTypeCtrl.text.trim(),
              quantitySummary: qtyCtrl.text.trim(),
              shelterName: shelterCtrl.text.trim(),
            );
        ref.invalidate(organizationDashboardProvider);
        ref.invalidate(aidHistoryProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr('Aid distribution recorded.', 'تم تسجيل توزيع المساعدة.'),
              ),
            ),
          );
        }
      } catch (err) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ErrorMapper.fromObject(err).message)),
          );
        }
      }
    }

    refCtrl.dispose();
    aidTypeCtrl.dispose();
    qtyCtrl.dispose();
    shelterCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final orgAsync = ref.watch(organizationDashboardProvider);

    return orgAsync.when(
      loading: () => const LoadingStateView(),
      error: (err, _) => ErrorStateView(
        error: err,
        onRetry: () => ref.invalidate(organizationDashboardProvider),
      ),
      data: (result) {
        final data = result.data;
        final profile = data.profile;

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(organizationDashboardProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              DemoModeBanner(visible: result.isDemoFallback),

              // Organization Profile Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Icon(
                              Icons.business_center_outlined,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.name,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${profile.registrationCode} • ${profile.contactEmail}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (profile.isVerified)
                            Chip(
                              avatar: const Icon(
                                Icons.verified_rounded,
                                size: 16,
                              ),
                              label: Text(s.tr('Verified', 'معتمدة')),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: profile.focusAreas
                            .map((f) => Chip(label: Text(f)))
                            .toList(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _showRecordAidDialog(context, ref),
                              icon: const Icon(Icons.inventory_outlined, size: 18),
                              label: Text(
                                s.tr('Record Aid', 'تسجيل مساعدة'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.push('/qr/scan'),
                              icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                              label: Text(s.qrScanner),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // KPI Metrics
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.45,
                children: [
                  MetricTileCard(
                    label: s.tr('Incoming Referrals', 'الإحالات الواردة'),
                    value: '${data.incomingReferrals.length}',
                    icon: Icons.move_to_inbox_outlined,
                  ),
                  MetricTileCard(
                    label: s.tr('Uncovered Needs', 'احتياجات غير مغطاة'),
                    value: '${data.uncoveredNeeds.length}',
                    icon: Icons.warning_amber_rounded,
                    accentColor: const Color(0xFFD97706),
                  ),
                  MetricTileCard(
                    label: s.tr('Active Services', 'الخدمات المتاحة'),
                    value:
                        '${data.services.where((sv) => sv.isAvailable).length}/${data.services.length}',
                    icon: Icons.medical_services_outlined,
                    accentColor: const Color(0xFF1565C0),
                  ),
                  MetricTileCard(
                    label: s.tr('Aid Distributions', 'توزيعات المساعدة'),
                    value: '${data.aidDistributions.length}',
                    icon: Icons.volunteer_activism_outlined,
                    accentColor: const Color(0xFF1E7E4E),
                  ),
                ],
              ),

              // Incoming Referrals
              SectionHeader(
                title: s.tr('Incoming Referrals', 'الإحالات الواردة'),
              ),
              ...data.incomingReferrals.map(
                (referral) => Padding(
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
                                  '${referral.beneficiaryRef} • ${s.tr(referral.serviceCategory.labelEn, referral.serviceCategory.labelAr)}',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              StatusBadge.fromUrgency(context, referral.urgency),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(referral.summary),
                          const SizedBox(height: 6),
                          Text(
                            '${referral.shelterName} • ${DateFormat.MMMd().format(referral.referredAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              StatusBadge.fromRequestStatus(
                                context,
                                referral.status,
                              ),
                              const Spacer(),
                              if (referral.status != RequestStatus.fulfilled)
                                FilledButton.tonal(
                                  onPressed: () async {
                                    final next =
                                        referral.status == RequestStatus.inProgress
                                        ? RequestStatus.fulfilled
                                        : RequestStatus.inProgress;
                                    await ref
                                        .read(accessBridgeRepositoryProvider)
                                        .updateReferralStatus(
                                          referralId: referral.id,
                                          newStatus: next,
                                        );
                                    ref.invalidate(organizationDashboardProvider);
                                  },
                                  child: Text(
                                    referral.status == RequestStatus.inProgress
                                        ? s.tr('Mark Fulfilled', 'إنهاء الإحالة')
                                        : s.tr('Accept & Start', 'قبول وبدء'),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Uncovered Needs
              SectionHeader(
                title: s.tr('Uncovered Needs', 'الاحتياجات غير المغطاة'),
              ),
              if (data.uncoveredNeeds.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      s.tr(
                        'All tracked needs currently have partner coverage.',
                        'جميع الاحتياجات المسجلة مغطاة حالياً.',
                      ),
                    ),
                  ),
                )
              else
                ...data.uncoveredNeeds.map(
                  (need) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          '${s.tr(need.category.labelEn, need.category.labelAr)} (${need.referenceCode})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(need.description),
                            const SizedBox(height: 4),
                            StatusBadge.fromUrgency(context, need.urgency),
                          ],
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            await ref
                                .read(accessBridgeRepositoryProvider)
                                .claimUncoveredNeed(need.id);
                            ref.invalidate(organizationDashboardProvider);
                            ref.invalidate(needsListProvider);
                          },
                          child: Text(s.tr('Cover', 'تغطية')),
                        ),
                      ),
                    ),
                  ),
                ),

              // Available Services
              SectionHeader(
                title: s.tr('Available Services', 'الخدمات المتاحة'),
              ),
              ...data.services.map(
                (service) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: SwitchListTile(
                      value: service.isAvailable,
                      onChanged: (value) async {
                        await ref
                            .read(accessBridgeRepositoryProvider)
                            .toggleOrganizationService(service.id, value);
                        ref.invalidate(organizationDashboardProvider);
                      },
                      title: Text(
                        service.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${service.operatingArea} • ${service.activeCases}/${service.capacityPerWeek} ${s.tr('weekly capacity', 'السعة الأسبوعية')}',
                      ),
                    ),
                  ),
                ),
              ),

              // Coverage Statistics
              SectionHeader(
                title: s.tr('Coverage Statistics', 'إحصائيات التغطية'),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: data.coverageStats.map((stat) {
                      final pct = (stat.ratio * 100).round();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    stat.categoryLabel,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${stat.coveredCount}/${stat.totalCount} ($pct%)',
                                  style: theme.textTheme.labelMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: stat.ratio,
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
            ],
          ),
        );
      },
    );
  }
}
