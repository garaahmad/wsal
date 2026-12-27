import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../shared/feature_providers.dart';

/// Feature 4: Service Request detail screen (deep-linked from notifications & dashboard).
class ServiceRequestDetailScreen extends ConsumerWidget {
  const ServiceRequestDetailScreen({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final detailAsync = ref.watch(serviceRequestDetailProvider(requestId));

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Service Request Details', 'تفاصيل طلب الخدمة')),
      ),
      body: detailAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(serviceRequestDetailProvider(requestId)),
        ),
        data: (result) {
          final req = result.data;
          if (req == null) {
            return EmptyStateView(
              icon: Icons.search_off_rounded,
              title: s.tr('Service request not found', 'طلب الخدمة غير موجود'),
            );
          }

          final steps = const [
            RequestStatus.submitted,
            RequestStatus.underReview,
            RequestStatus.referred,
            RequestStatus.inProgress,
            RequestStatus.fulfilled,
          ];
          final currentIdx = steps.indexOf(req.status);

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
                      Text(
                        req.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge.fromRequestStatus(context, req.status),
                          StatusBadge.fromUrgency(context, req.urgency),
                          Chip(
                            label: Text(
                              s.tr(req.category.labelEn, req.category.labelAr),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(req.description, style: theme.textTheme.bodyLarge),
                      const Divider(height: 24),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.tag_rounded),
                        title: Text(s.tr('Reference Code', 'الرمز المرجعي')),
                        subtitle: Text(req.referenceCode),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.business_outlined),
                        title: Text(s.tr('Service Provider', 'الجهة المقدمة للخدمة')),
                        subtitle: Text(
                          req.providerName ??
                              s.tr('Pending referral assignment', 'بانتظار الإحالة'),
                        ),
                      ),
                      if (req.appointmentInfo != null)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.event_available_outlined),
                          title: Text(s.tr('Scheduled Appointment', 'الموعد المحدد')),
                          subtitle: Text(req.appointmentInfo!),
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_today_outlined),
                        title: Text(s.tr('Submitted On', 'تاريخ الإرسال')),
                        subtitle: Text(
                          DateFormat.yMMMd().add_jm().format(req.createdAt),
                        ),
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
                        s.tr('Progress Tracker', 'متابعة التقدم'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...steps.asMap().entries.map((entry) {
                        final done = currentIdx >= entry.key && currentIdx != -1;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            done
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: done
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outline,
                          ),
                          title: Text(
                            s.tr(entry.value.labelEn, entry.value.labelAr),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
