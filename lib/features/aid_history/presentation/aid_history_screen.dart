import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';

/// Aid History screen showing all verified humanitarian aid deliveries + PDF export shortcut.
class AidHistoryScreen extends ConsumerStatefulWidget {
  const AidHistoryScreen({super.key});

  @override
  ConsumerState<AidHistoryScreen> createState() => _AidHistoryScreenState();
}

class _AidHistoryScreenState extends ConsumerState<AidHistoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final historyAsync = ref.watch(aidHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.aidHistory),
        actions: [
          IconButton(
            tooltip: s.tr('Export Aid History PDF', 'تصدير سجل المساعدات PDF'),
            onPressed: () => context.push('/pdf-export?type=aid_history'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      body: historyAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(aidHistoryProvider),
        ),
        data: (result) {
          final items = result.data.where((r) {
            if (_query.trim().isEmpty) return true;
            final q = _query.trim().toLowerCase();
            return r.aidType.toLowerCase().contains(q) ||
                r.organizationName.toLowerCase().contains(q) ||
                r.shelterName.toLowerCase().contains(q);
          }).toList(growable: false);

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(aidHistoryProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: result.isDemoFallback),
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: s.tr(
                      'Search by aid type, organization, or shelter...',
                      'ابحث بنوع المساعدة أو المنظمة أو مركز الإيواء...',
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  EmptyStateView(
                    icon: Icons.history_rounded,
                    title: s.tr(
                      'No aid distribution records found',
                      'لا توجد سجلات مساعدات متاحة',
                    ),
                  )
                else
                  ...items.map(
                    (record) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      record.aidType,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (record.verifiedByQr)
                                    Chip(
                                      avatar: const Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        s.tr('QR Verified', 'موثق بـ QR'),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                record.quantitySummary,
                                style: theme.textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 10),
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
                                      record.organizationName,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    DateFormat.yMMMd().format(
                                      record.distributedAt,
                                    ),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                record.shelterName,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (record.notes != null &&
                                  record.notes!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  record.notes!,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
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
