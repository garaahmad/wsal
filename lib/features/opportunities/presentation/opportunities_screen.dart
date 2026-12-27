import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../shared/feature_providers.dart';

/// Feature 9: Opportunities
///
/// - Displays available humanitarian, scholarship, accessibility, and livelihood opportunities.
/// - Opens external application URLs via `url_launcher`.
/// - Provides a direct registration shortcut.
/// - Tracks application status ONLY when supported and confirmed by backend.
/// - NEVER claims an application was submitted simply because the user tapped an external link.
class OpportunitiesScreen extends ConsumerWidget {
  const OpportunitiesScreen({super.key});

  Future<void> _openApplicationUrl(
    BuildContext context,
    WidgetRef ref,
    OpportunityItem opportunity,
  ) async {
    final s = context.s;
    final uri = Uri.tryParse(opportunity.applicationUrl);
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr('Invalid application URL.', 'رابط التقديم غير صالح.'),
          ),
        ),
      );
      return;
    }

    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    await ref
        .read(accessBridgeRepositoryProvider)
        .recordOpportunityLinkOpened(opportunity.id);
    ref.invalidate(opportunitiesProvider);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text(
            launched
                ? s.tr(
                    'External application link opened. Submission is NOT confirmed until you complete the external form and the partner confirms it.',
                    'تم فتح رابط التقديم الخارجي. لا يُعد الطلب مُرسلاً حتى تُكمل النموذج الخارجي ويتم تأكيده رسمياً.',
                  )
                : s.tr(
                    'Link logged (${opportunity.applicationUrl}). Open in your browser to submit; status remains unconfirmed until verified.',
                    'تم تسجيل الرابط (${opportunity.applicationUrl}). افتحه في المتصفح للتقديم؛ تبقى الحالة غير مؤكدة حتى التوثيق.',
                  ),
          ),
        ),
      );
    }
  }

  StatusBadge _statusBadge(
    BuildContext context,
    OpportunityApplicationStatus status,
  ) {
    final s = context.s;
    final label = s.tr(status.labelEn, status.labelAr);
    return switch (status) {
      OpportunityApplicationStatus.notStarted => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFECEFF1),
        foregroundColor: const Color(0xFF37474F),
      ),
      OpportunityApplicationStatus.externalLinkOpened => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFF8E1),
        foregroundColor: const Color(0xFF8D6E00),
        icon: Icons.open_in_new_rounded,
      ),
      OpportunityApplicationStatus.confirmedSubmitted => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE3F2FD),
        foregroundColor: const Color(0xFF0D47A1),
        icon: Icons.verified_outlined,
      ),
      OpportunityApplicationStatus.underReview => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE0F2F1),
        foregroundColor: const Color(0xFF004D40),
        icon: Icons.hourglass_bottom_rounded,
      ),
      OpportunityApplicationStatus.accepted => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE8F5E9),
        foregroundColor: const Color(0xFF1B5E20),
        icon: Icons.check_circle_outline,
      ),
      OpportunityApplicationStatus.rejected => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFEBEE),
        foregroundColor: const Color(0xFFB71C1C),
      ),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final oppsAsync = ref.watch(opportunitiesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.opportunities),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/register-beneficiary'),
            icon: const Icon(Icons.how_to_reg_outlined, size: 18),
            label: Text(s.tr('Register', 'تسجيل')),
          ),
        ],
      ),
      body: oppsAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(opportunitiesProvider),
        ),
        data: (result) {
          final items = result.data;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(opportunitiesProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: result.isDemoFallback),
                // Registration shortcut banner
                Card(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.badge_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      s.tr(
                        'Need a Beneficiary Reference Number first?',
                        'هل تحتاج إلى رقم مرجعي للمستفيد أولاً؟',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      s.tr(
                        'Complete family registration to use your verified reference in partner applications.',
                        'أكمل تسجيل الأسرة لاستخدام رقمك المرجعي الموثق في طلبات الفرص.',
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      key: const Key('opp_registration_shortcut_btn'),
                      onPressed: () => context.push('/register-beneficiary'),
                      child: Text(s.tr('Register', 'تسجيل')),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  EmptyStateView(
                    icon: Icons.workspace_premium_outlined,
                    title: s.tr(
                      'No open opportunities right now',
                      'لا توجد فرص متاحة حالياً',
                    ),
                  )
                else
                  ...items.map(
                    (opp) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      opp.title,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${opp.organizationName} • ${opp.category}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(opp.description),
                              if (opp.eligibilitySummary != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '${s.tr('Eligibility:', 'شروط الأهلية:')} ${opp.eligibilitySummary}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (opp.supportsStatusTracking)
                                    _statusBadge(context, opp.applicationStatus)
                                  else
                                    StatusBadge(
                                      label: s.tr(
                                        'External Portal (No Auto-Tracking)',
                                        'بوابة خارجية (بدون تتبع تلقائي)',
                                      ),
                                      backgroundColor: const Color(0xFFECEFF1),
                                      foregroundColor: const Color(0xFF37474F),
                                    ),
                                  Text(
                                    '${s.tr('Deadline:', 'آخر موعد:')} ${DateFormat.yMMMd().format(opp.deadline)}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: Key('opp_open_url_${opp.id}'),
                                      onPressed: () => _openApplicationUrl(
                                        context,
                                        ref,
                                        opp,
                                      ),
                                      icon: const Icon(
                                        Icons.open_in_new_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        s.tr(
                                          'Open Application URL',
                                          'فتح رابط التقديم',
                                        ),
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
              ],
            ),
          );
        },
      ),
    );
  }
}
