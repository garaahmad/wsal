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

/// Feature 4: Service Requests
///
/// Supports Healthcare, Education, Legal assistance, Psychological support,
/// Accessibility services, and Other humanitarian services.
class ServiceRequestsScreen extends ConsumerStatefulWidget {
  const ServiceRequestsScreen({super.key});

  @override
  ConsumerState<ServiceRequestsScreen> createState() =>
      _ServiceRequestsScreenState();
}

class _ServiceRequestsScreenState extends ConsumerState<ServiceRequestsScreen> {
  ServiceRequestCategory? _selectedCategory;

  IconData _categoryIcon(ServiceRequestCategory category) {
    return switch (category) {
      ServiceRequestCategory.healthcare => Icons.local_hospital_outlined,
      ServiceRequestCategory.education => Icons.school_outlined,
      ServiceRequestCategory.legalAssistance => Icons.balance_outlined,
      ServiceRequestCategory.psychologicalSupport =>
        Icons.psychology_alt_outlined,
      ServiceRequestCategory.accessibilityServices =>
        Icons.accessible_forward_rounded,
      ServiceRequestCategory.otherHumanitarian =>
        Icons.volunteer_activism_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final requestsAsync = ref.watch(serviceRequestsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Service Requests', 'طلبات الخدمات')),
        actions: [
          IconButton(
            tooltip: s.tr('Refresh', 'تحديث'),
            onPressed: () => ref.invalidate(serviceRequestsProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('service_req_add_fab'),
        onPressed: () => context.push('/service-requests/new'),
        icon: const Icon(Icons.add_rounded),
        label: Text(s.tr('New Request', 'طلب خدمة')),
      ),
      body: requestsAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(serviceRequestsProvider),
        ),
        data: (result) {
          final filtered = _selectedCategory == null
              ? result.data
              : result.data
                    .where((r) => r.category == _selectedCategory)
                    .toList(growable: false);

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(serviceRequestsProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                DemoModeBanner(visible: result.isDemoFallback),
                // Quick category cards for all 6 required humanitarian categories
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        selected: _selectedCategory == null,
                        label: Text(s.all),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 8),
                      ...ServiceRequestCategory.values.map(
                        (cat) => Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            avatar: Icon(_categoryIcon(cat), size: 16),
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
                const SizedBox(height: 14),
                if (filtered.isEmpty)
                  EmptyStateView(
                    icon: Icons.support_agent_outlined,
                    title: s.tr(
                      'No service requests in this category',
                      'لا توجد طلبات خدمة ضمن هذه الفئة',
                    ),
                    action: FilledButton.icon(
                      onPressed: () => context.push('/service-requests/new'),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        s.tr('Create Service Request', 'إنشاء طلب خدمة'),
                      ),
                    ),
                  )
                else
                  ...filtered.map(
                    (req) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () =>
                              context.push('/service-requests/${req.id}'),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: theme
                                          .colorScheme
                                          .primaryContainer,
                                      foregroundColor: theme
                                          .colorScheme
                                          .onPrimaryContainer,
                                      child: Icon(_categoryIcon(req.category)),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            req.title,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            s.tr(
                                              req.category.labelEn,
                                              req.category.labelAr,
                                            ),
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .primary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    StatusBadge.fromUrgency(
                                      context,
                                      req.urgency,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  req.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StatusBadge.fromRequestStatus(
                                      context,
                                      req.status,
                                    ),
                                    Text(
                                      req.referenceCode,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                    Text(
                                      DateFormat.yMMMd().format(req.createdAt),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                                if (req.appointmentInfo != null) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme
                                          .colorScheme
                                          .secondaryContainer
                                          .withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.event_available_outlined,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            req.appointmentInfo!,
                                            style: theme.textTheme.labelMedium,
                                          ),
                                        ),
                                      ],
                                    ),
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
