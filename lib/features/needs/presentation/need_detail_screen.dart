import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../shared/feature_providers.dart';

/// Feature 3: Need Detail & Status Tracking screen (also a notification deep-link target).
class NeedDetailScreen extends ConsumerWidget {
  const NeedDetailScreen({super.key, required this.needId});

  final String needId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final detailAsync = ref.watch(needDetailProvider(needId));

    return Scaffold(
      appBar: AppBar(title: Text(s.tr('Need Status & Details', 'تفاصيل وحالة الاحتياج'))),
      body: detailAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(needDetailProvider(needId)),
        ),
        data: (result) {
          final need = result.data;
          if (need == null) {
            return EmptyStateView(
              icon: Icons.search_off_rounded,
              title: s.tr('Need record not found', 'لم يتم العثور على الاحتياج'),
            );
          }

          final steps = const [
            RequestStatus.submitted,
            RequestStatus.underReview,
            RequestStatus.inProgress,
            RequestStatus.fulfilled,
          ];
          final currentIdx = steps.indexOf(need.status);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DemoModeBanner(visible: result.isDemoFallback),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.tr(need.category.labelEn, need.category.labelAr),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatusBadge.fromUrgency(context, need.urgency),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge.fromRequestStatus(context, need.status),
                          Chip(label: Text(need.referenceCode)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(need.description, style: theme.textTheme.bodyLarge),
                      const Divider(height: 24),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.home_work_outlined),
                        title: Text(s.tr('Shelter', 'مركز الإيواء')),
                        subtitle: Text(need.shelterName ?? '-'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.volunteer_activism_outlined),
                        title: Text(s.tr('Assigned Organization', 'المنظمة المسؤولة')),
                        subtitle: Text(
                          need.assignedOrganization ??
                              s.tr('Awaiting partner assignment', 'بانتظار إسناد منظمة'),
                        ),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule_outlined),
                        title: Text(s.tr('Submitted', 'تاريخ التسجيل')),
                        subtitle: Text(DateFormat.yMMMd().add_jm().format(need.createdAt)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Request Status Timeline', 'مسار متابعة الحالة'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...steps.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final step = entry.value;
                        final completed = currentIdx >= idx && currentIdx != -1;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            completed
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: completed
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outline,
                          ),
                          title: Text(
                            s.tr(step.labelEn, step.labelAr),
                            style: TextStyle(
                              fontWeight: completed
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              if (need.attachments.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Supporting Documents', 'المستندات المرفقة'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...need.attachments.map(
                          (doc) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.description_outlined),
                            title: Text(doc.name),
                            subtitle: Text(doc.formattedSize),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
