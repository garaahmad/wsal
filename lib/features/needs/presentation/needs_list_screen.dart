import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../shared/feature_providers.dart';

/// Feature 3: Needs Management — list, filter, track request status, and add needs.
class NeedsListScreen extends ConsumerStatefulWidget {
  const NeedsListScreen({super.key});

  @override
  ConsumerState<NeedsListScreen> createState() => _NeedsListScreenState();
}

class _NeedsListScreenState extends ConsumerState<NeedsListScreen> {
  NeedCategory? _selectedCategory;
  RequestStatus? _selectedStatus;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final needsAsync = ref.watch(needsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Needs Management', 'إدارة الاحتياجات')),
        actions: [
          IconButton(
            tooltip: s.tr('Refresh', 'تحديث'),
            onPressed: () => ref.invalidate(needsListProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('needs_add_fab'),
        onPressed: () => context.push('/needs/new'),
        icon: const Icon(Icons.add_rounded),
        label: Text(s.tr('Register Need', 'تسجيل احتياج')),
      ),
      body: needsAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(needsListProvider),
        ),
        data: (result) {
          final filtered = result.data.where((item) {
            final matchesCat =
                _selectedCategory == null || item.category == _selectedCategory;
            final matchesStatus =
                _selectedStatus == null || item.status == _selectedStatus;
            return matchesCat && matchesStatus;
          }).toList(growable: false);

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(needsListProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                DemoModeBanner(visible: result.isDemoFallback),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        selected: _selectedCategory == null,
                        label: Text(s.all),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 8),
                      ...NeedCategory.values.map(
                        (cat) => Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            selected: _selectedCategory == cat,
                            label: Text(s.tr(cat.labelEn, cat.labelAr)),
                            onSelected: (_) =>
                                setState(() => _selectedCategory = cat),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        selected: _selectedStatus == null,
                        label: Text(s.tr('All Statuses', 'كل الحالات')),
                        onSelected: (_) =>
                            setState(() => _selectedStatus = null),
                      ),
                      const SizedBox(width: 8),
                      ...const [
                        RequestStatus.submitted,
                        RequestStatus.underReview,
                        RequestStatus.inProgress,
                        RequestStatus.fulfilled,
                      ].map(
                        (st) => Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            selected: _selectedStatus == st,
                            label: Text(s.tr(st.labelEn, st.labelAr)),
                            onSelected: (_) => setState(
                              () => _selectedStatus =
                                  _selectedStatus == st ? null : st,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: s.tr(
                      'No needs match this filter',
                      'لا توجد احتياجات مطابقة للتصفية',
                    ),
                    action: FilledButton.icon(
                      onPressed: () => context.push('/needs/new'),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(s.tr('Register a Need', 'تسجيل احتياج جديد')),
                    ),
                  )
                else
                  ...filtered.map(
                    (need) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => context.push('/needs/${need.id}'),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        s.tr(
                                          need.category.labelEn,
                                          need.category.labelAr,
                                        ),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    StatusBadge.fromUrgency(
                                      context,
                                      need.urgency,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  need.description,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StatusBadge.fromRequestStatus(
                                      context,
                                      need.status,
                                    ),
                                    Text(
                                      need.referenceCode,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                    if (need.attachments.isNotEmpty)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.attach_file_rounded,
                                            size: 16,
                                          ),
                                          Text(
                                            '${need.attachments.length}',
                                            style: theme.textTheme.labelMedium,
                                          ),
                                        ],
                                      ),
                                    Text(
                                      DateFormat.yMMMd().format(need.createdAt),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                                if (need.assignedOrganization != null) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.volunteer_activism_outlined,
                                        size: 16,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          need.assignedOrganization!,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.primary,
                                                fontWeight: FontWeight.w600,
                                              ),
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
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
