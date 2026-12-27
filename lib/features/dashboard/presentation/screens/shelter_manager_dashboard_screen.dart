import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../shared/data/access_bridge_repository.dart';
import '../../../../shared/widgets/demo_mode_banner.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../shared/feature_providers.dart';
import '../../../shared/localization/feature_strings.dart';

/// Feature 7: Shelter Manager Dashboard integrated into Core's [DashboardShell].
class ShelterManagerDashboardScreen extends ConsumerStatefulWidget {
  const ShelterManagerDashboardScreen({super.key});

  @override
  ConsumerState<ShelterManagerDashboardScreen> createState() =>
      _ShelterManagerDashboardScreenState();
}

class _ShelterManagerDashboardScreenState
    extends ConsumerState<ShelterManagerDashboardScreen> {
  String _familyQuery = '';

  Future<void> _showFieldVisitDialog(String shelterName) async {
    final values = await showDialog<_FieldVisitFormValues>(
      context: context,
      builder: (_) => const _RequestFieldVisitDialog(),
    );
    if (values == null) return;

    await ref
        .read(accessBridgeRepositoryProvider)
        .createFieldVisitRequest(
          shelterName: shelterName,
          organizationName: values.organizationName,
          purpose: values.purpose,
          requestedDate: DateTime.now().add(const Duration(days: 3)),
          teamSize: values.teamSize,
        );
    ref.invalidate(shelterManagerDashboardProvider);
    ref.invalidate(superAdminDashboardProvider);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final shelterAsync = ref.watch(shelterManagerDashboardProvider);

    return KeyedSubtree(
      key: const Key('shelter_manager_dashboard'),
      child: shelterAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(shelterManagerDashboardProvider),
        ),
        data: (result) {
          final data = result.data;
          final shelter = data.shelter;
          final filteredFamilies = data.families.where((f) {
            if (_familyQuery.trim().isEmpty) return true;
            final q = _familyQuery.trim().toLowerCase();
            return f.familyName.toLowerCase().contains(q) ||
                f.headOfHousehold.toLowerCase().contains(q) ||
                f.beneficiaryRef.toLowerCase().contains(q);
          }).toList(growable: false);

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(shelterManagerDashboardProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                DemoModeBanner(
                  visible: result.isDemoFallback,
                  endpointNotice: result.notice,
                ),

                // Shelter Information Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.home_work_rounded,
                              color: theme.colorScheme.primary,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shelter.name,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    '${shelter.region} • ${shelter.contactPhone}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.tr('Shelter Occupancy', 'نسبة الإشغال'),
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                            Text(
                              '${shelter.registeredFamiliesCount} / ${shelter.capacityFamilies} ${s.tr('families', 'أسرة')}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: shelter.occupancyRatio,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: shelter.availableUtilities
                              .map((u) => Chip(label: Text(u)))
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // KPI Cards
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.45,
                  children: [
                    MetricTileCard(
                      label: s.tr('Registered Families', 'الأسر المسجلة'),
                      value: '${shelter.registeredFamiliesCount}',
                      icon: Icons.family_restroom_outlined,
                      onTap: () =>
                          context.push(RouteNames.beneficiaryRegistration),
                    ),
                    MetricTileCard(
                      label: s.tr('Total Needs', 'إجمالي الاحتياجات'),
                      value: '${data.totalNeedsCount}',
                      icon: Icons.inventory_2_outlined,
                      accentColor: const Color(0xFF1565C0),
                      onTap: () => context.push(RouteNames.needs),
                    ),
                    MetricTileCard(
                      label: s.tr('Urgent Cases', 'الحالات العاجلة'),
                      value: '${data.urgentCases.length}',
                      icon: Icons.priority_high_rounded,
                      accentColor: const Color(0xFFC62828),
                    ),
                    MetricTileCard(
                      label: s.tr('Potential Duplicates', 'تكرارات محتملة'),
                      value:
                          '${data.potentialDuplicates.where((d) => !d.isResolved).length}',
                      icon: Icons.content_copy_rounded,
                      accentColor: const Color(0xFFD97706),
                    ),
                  ],
                ),

                // Potential Duplicates Review
                SectionHeader(
                  title: s.tr(
                    'Potential Duplicates',
                    'مراجعة التكرارات المحتملة',
                  ),
                ),
                ...data.potentialDuplicates.map(
                  (dup) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      key: Key('shelter_duplicate_${dup.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${dup.familyName} (${dup.primaryRef} ↔ ${dup.candidateRef})',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Chip(label: Text('${dup.similarityScore}%')),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(dup.reason, style: theme.textTheme.bodySmall),
                            const SizedBox(height: 10),
                            if (dup.isResolved)
                              Chip(
                                key: Key('shelter_duplicate_resolved_${dup.id}'),
                                avatar: const Icon(
                                  Icons.check_circle_outline,
                                  size: 16,
                                ),
                                label: Text(
                                  '${s.tr('Resolved:', 'تم الحسم:')} ${dup.resolvedAction}',
                                ),
                              )
                            else
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      key: Key('shelter_dup_dismiss_${dup.id}'),
                                      onPressed: () async {
                                        await ref
                                            .read(
                                              accessBridgeRepositoryProvider,
                                            )
                                            .resolveDuplicate(
                                              duplicateId: dup.id,
                                              resolution: 'distinct_family',
                                            );
                                        ref.invalidate(
                                          shelterManagerDashboardProvider,
                                        );
                                      },
                                      child: Text(
                                        s.tr('Not Duplicate', 'ليست مكررة'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton(
                                      key: Key('shelter_dup_merge_${dup.id}'),
                                      onPressed: () async {
                                        await ref
                                            .read(
                                              accessBridgeRepositoryProvider,
                                            )
                                            .resolveDuplicate(
                                              duplicateId: dup.id,
                                              resolution: 'merged',
                                            );
                                        ref.invalidate(
                                          shelterManagerDashboardProvider,
                                        );
                                      },
                                      child: Text(
                                        s.tr('Confirm & Merge', 'تأكيد ودمج'),
                                      ),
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

                // Urgent Cases
                SectionHeader(
                  title: s.tr('Urgent Cases', 'الحالات الحرجة والعاجلة'),
                ),
                ...data.urgentCases.map(
                  (need) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        onTap: () =>
                            context.push('${RouteNames.needs}/${need.id}'),
                        title: Text(
                          '${s.tr(need.category.labelEn, need.category.labelAr)} • ${need.beneficiaryRef ?? need.referenceCode}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(need.description),
                        ),
                        trailing: StatusBadge.fromUrgency(
                          context,
                          need.urgency,
                        ),
                      ),
                    ),
                  ),
                ),

                // Registered Families Search & List
                SectionHeader(
                  title: s.tr('Registered Families', 'الأسر المسجلة'),
                  actionLabel: s.tr('Register Family', 'تسجيل أسرة'),
                  onAction: () =>
                      context.push(RouteNames.beneficiaryRegistration),
                ),
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: s.tr(
                      'Search family name or reference number...',
                      'ابحث باسم العائلة أو الرقم المرجعي...',
                    ),
                  ),
                  onChanged: (v) => setState(() => _familyQuery = v),
                ),
                const SizedBox(height: 10),
                ...filteredFamilies.map(
                  (fam) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${fam.memberCount}')),
                        title: Text(
                          '${fam.headOfHousehold} (${fam.familyName})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${fam.beneficiaryRef} • ${fam.openNeedsCount} ${s.tr('open needs', 'احتياجات مفتوحة')}',
                        ),
                        trailing: fam.hasUrgentCase
                            ? const Icon(
                                Icons.warning_amber_rounded,
                                color: Color(0xFFC62828),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),

                // Field Visit Requests
                SectionHeader(
                  title: s.tr('Field Visit Requests', 'طلبات الزيارات الميدانية'),
                  actionLabel: s.tr('New Request', 'طلب جديد'),
                  onAction: () => _showFieldVisitDialog(shelter.name),
                ),
                ...data.fieldVisits.map(
                  (visit) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          visit.organizationName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${visit.purpose}\n${DateFormat.yMMMd().format(visit.requestedDate)} • ${visit.teamSize} ${s.tr('staff', 'موظفين')}',
                        ),
                        isThreeLine: true,
                        trailing: StatusBadge.fromFieldVisitStatus(
                          context,
                          visit.status,
                        ),
                      ),
                    ),
                  ),
                ),

                // Aid Distribution Summary
                SectionHeader(
                  title: s.tr(
                    'Recent Aid Distribution',
                    'توزيع المساعدات الأخير',
                  ),
                  actionLabel: s.qrScanner,
                  onAction: () => context.push(RouteNames.qrScanner),
                ),
                ...data.aidDistributions.take(3).map(
                  (aid) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.local_shipping_outlined),
                        title: Text(aid.aidType),
                        subtitle: Text(
                          '${aid.beneficiaryRef} • ${aid.organizationName}',
                        ),
                        trailing: Text(
                          DateFormat.MMMd().format(aid.distributedAt),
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

class _FieldVisitFormValues {
  const _FieldVisitFormValues({
    required this.organizationName,
    required this.purpose,
    required this.teamSize,
  });

  final String organizationName;
  final String purpose;
  final int teamSize;
}

class _RequestFieldVisitDialog extends StatefulWidget {
  const _RequestFieldVisitDialog();

  @override
  State<_RequestFieldVisitDialog> createState() =>
      _RequestFieldVisitDialogState();
}

class _RequestFieldVisitDialogState extends State<_RequestFieldVisitDialog> {
  final _formKey = GlobalKey<FormState>();
  final _orgCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController();
  final _teamCtrl = TextEditingController(text: '4');

  @override
  void dispose() {
    _orgCtrl.dispose();
    _purposeCtrl.dispose();
    _teamCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AlertDialog(
      title: Text(s.tr('Request Field Visit', 'طلب زيارة ميدانية')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _orgCtrl,
                decoration: InputDecoration(
                  labelText: s.tr('Partner Organization *', 'المنظمة الشريكة *'),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? s.requiredField : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _purposeCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: s.tr('Visit Purpose *', 'الغرض من الزيارة *'),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 5) ? s.requiredField : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _teamCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: s.tr('Team Size', 'عدد الفريق'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.of(context).pop(
              _FieldVisitFormValues(
                organizationName: _orgCtrl.text.trim(),
                purpose: _purposeCtrl.text.trim(),
                teamSize: int.tryParse(_teamCtrl.text.trim()) ?? 3,
              ),
            );
          },
          child: Text(s.submit),
        ),
      ],
    );
  }
}
