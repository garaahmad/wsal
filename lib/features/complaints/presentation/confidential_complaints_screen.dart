import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/models/user_role.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../auth/presentation/providers/auth_controller.dart';
import '../../shared/extensions/user_role_permissions.dart';
import '../../shared/localization/feature_strings.dart';

/// Feature 5: Confidential Complaints
///
/// - Strictly anonymous submission (zero PII / auth token omitted).
/// - Issues private tracking reference.
/// - Private status lookup by tracking reference without exposing identity.
/// - NEVER displays confidential complaints queue to unauthorized users.
class ConfidentialComplaintsScreen extends ConsumerStatefulWidget {
  const ConfidentialComplaintsScreen({super.key});

  @override
  ConsumerState<ConfidentialComplaintsScreen> createState() =>
      _ConfidentialComplaintsScreenState();
}

class _ConfidentialComplaintsScreenState
    extends ConsumerState<ConfidentialComplaintsScreen> {
  final _submitFormKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _trackingInputController = TextEditingController();

  String _selectedCategory = 'Distribution Fairness';
  bool _submitting = false;
  ComplaintReceipt? _latestReceipt;
  bool _submitDemoFallback = false;

  bool _trackingLoading = false;
  ComplaintTrackingInfo? _trackedInfo;
  bool _trackingSearched = false;
  bool _trackDemoFallback = false;

  List<ConfidentialComplaintCase>? _authorizedQueue;
  bool _queueLoading = false;
  bool _queueDemoFallback = false;
  Object? _queueError;

  static const _categories = [
    ('Distribution Fairness', 'عدالة توزيع المساعدات'),
    ('Service Accessibility', 'إتاحة الخدمات وذوي الإعاقة'),
    ('Safeguarding & Protection', 'الحماية والسلامة'),
    ('Staff Conduct', 'سلوك العاملين'),
    ('Data Privacy Concern', 'مخاوف خصوصية البيانات'),
    ('Other Confidential Matter', 'موضوع سري آخر'),
  ];

  @override
  void dispose() {
    _descriptionController.dispose();
    _trackingInputController.dispose();
    super.dispose();
  }

  Future<void> _submitAnonymousComplaint() async {
    if (_submitFormKey.currentState?.validate() != true) return;
    setState(() => _submitting = true);

    try {
      final result = await ref
          .read(accessBridgeRepositoryProvider)
          .submitAnonymousComplaint(
            category: _selectedCategory,
            description: _descriptionController.text.trim(),
          );
      if (mounted) {
        setState(() {
          _latestReceipt = result.data;
          _submitDemoFallback = result.isDemoFallback;
          _descriptionController.clear();
          _trackingInputController.text = result.data.trackingReference;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorMapper.fromObject(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _lookupByTrackingRef() async {
    final code = _trackingInputController.text.trim();
    if (code.isEmpty) return;

    setState(() {
      _trackingLoading = true;
      _trackingSearched = true;
    });

    try {
      final result = await ref
          .read(accessBridgeRepositoryProvider)
          .trackAnonymousComplaint(code);
      if (mounted) {
        setState(() {
          _trackedInfo = result.data;
          _trackDemoFallback = result.isDemoFallback;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorMapper.fromObject(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _trackingLoading = false);
    }
  }

  Future<void> _loadAuthorizedQueue() async {
    final role = ref.read(authControllerProvider).role ?? UserRole.beneficiary;
    if (!role.canReviewConfidentialComplaints) return;
    setState(() {
      _queueLoading = true;
      _queueError = null;
    });
    try {
      final res = await ref
          .read(accessBridgeRepositoryProvider)
          .fetchAuthorizedConfidentialQueue(role);
      if (mounted) {
        setState(() {
          _authorizedQueue = res.data;
          _queueDemoFallback = res.isDemoFallback;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _queueError = error);
    } finally {
      if (mounted) setState(() => _queueLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final role = ref.watch(authControllerProvider).role ?? UserRole.beneficiary;
    final canReviewQueue = role.canReviewConfidentialComplaints;

    // Reset cached queue if role switches away from authorized oversight.
    if (!canReviewQueue && _authorizedQueue != null) {
      _authorizedQueue = null;
    }

    final tabCount = canReviewQueue ? 3 : 2;

    return DefaultTabController(
      key: ValueKey('complaints_tabs_$tabCount'),
      length: tabCount,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.tr('Confidential Complaints', 'الشكاوى السرية')),
          bottom: TabBar(
            onTap: (index) {
              if (canReviewQueue && index == 2 && _authorizedQueue == null) {
                _loadAuthorizedQueue();
              }
            },
            tabs: [
              Tab(
                icon: const Icon(Icons.lock_outline_rounded),
                text: s.tr('Submit', 'تقديم شكوى'),
              ),
              Tab(
                icon: const Icon(Icons.track_changes_rounded),
                text: s.tr('Track Status', 'تتبع الحالة'),
              ),
              if (canReviewQueue)
                Tab(
                  icon: const Icon(Icons.admin_panel_settings_outlined),
                  text: s.tr('Oversight', 'المراجعة السرية'),
                ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: Strictly Anonymous Submission
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: _submitDemoFallback),
                Card(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.tr(
                              'Your identity is never attached to this submission. No name, phone number, or account token is sent. Save your private tracking reference after submitting.',
                              'لا يتم ربط هويتك بهذه الشكوى إطلاقاً. لا يُرسل الاسم أو الهاتف أو رمز الحساب. احتفظ برقم التتبع الخاص بعد الإرسال.',
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_latestReceipt != null) ...[
                  Card(
                    color: const Color(0xFFE8F5E9),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr(
                              'Anonymous Complaint Recorded',
                              'تم تسجيل الشكوى السرية بنجاح',
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1B5E20),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            s.tr(
                              'Private Tracking Reference (save this securely):',
                              'رقم التتبع الخاص (احتفظ به في مكان آمن):',
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              SelectableText(
                                _latestReceipt!.trackingReference,
                                key: const Key('complaint_tracking_ref'),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF1B5E20),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: s.tr('Copy code', 'نسخ الرمز'),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: _latestReceipt!.trackingReference,
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        s.tr(
                                          'Private reference copied',
                                          'تم نسخ رقم التتبع الخاص',
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _submitFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _selectedCategory,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: s.tr('Complaint Category', 'فئة الشكوى'),
                            ),
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.$1,
                                    child: Text(s.tr(c.$1, c.$2)),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedCategory = v);
                              }
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('complaint_description_field'),
                            controller: _descriptionController,
                            maxLines: 5,
                            decoration: InputDecoration(
                              labelText: s.tr(
                                'Complaint Description *',
                                'تفاصيل الشكوى *',
                              ),
                              hintText: s.tr(
                                'Describe what happened, location/date if relevant. Avoid including your personal identity unless you choose to.',
                                'اشرح ما حدث والمكان والتاريخ إن أمكن. تجنب ذكر بياناتك الشخصية للحفاظ على سريتك.',
                              ),
                            ),
                            validator: (v) => (v == null || v.trim().length < 12)
                                ? s.tr(
                                    'Please enter at least 12 characters.',
                                    'يرجى إدخال 12 حرفاً على الأقل.',
                                  )
                                : null,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('complaint_submit_btn'),
                              onPressed:
                                  _submitting ? null : _submitAnonymousComplaint,
                              icon: _submitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.lock_rounded),
                              label: Text(
                                s.tr(
                                  'Submit Anonymously',
                                  'إرسال بشكل سري ومجهول',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // TAB 2: Private Status Tracking by Reference
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: _trackDemoFallback),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr(
                            'Check Confidential Status',
                            'التحقق من حالة الشكوى السرية',
                          ),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.tr(
                            'Enter your private tracking reference (e.g., CMP-7492-AX). No identity data is stored or displayed.',
                            'أدخل رقم التتبع الخاص بك (مثال: CMP-7492-AX). لا يتم تخزين أو عرض أي هوية شخصية.',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('complaint_track_input'),
                          controller: _trackingInputController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: s.tr(
                              'Private Tracking Reference',
                              'رقم التتبع الخاص',
                            ),
                            hintText: 'CMP-7492-AX',
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('complaint_track_btn'),
                            onPressed:
                                _trackingLoading ? null : _lookupByTrackingRef,
                            icon: const Icon(Icons.search_rounded),
                            label: Text(
                              s.tr('Check Status', 'استعلام عن الحالة'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_trackingLoading)
                  const LoadingStateView()
                else if (_trackedInfo != null)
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
                                  _trackedInfo!.trackingReference,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              StatusBadge(
                                label: s.tr(
                                  _trackedInfo!.status.labelEn,
                                  _trackedInfo!.status.labelAr,
                                ),
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                foregroundColor:
                                    theme.colorScheme.onPrimaryContainer,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${s.tr('Category:', 'الفئة:')} ${_trackedInfo!.category}',
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(_trackedInfo!.publicStatusNote),
                          const SizedBox(height: 10),
                          Text(
                            '${s.tr('Submitted:', 'تاريخ الإرسال:')} ${DateFormat.yMMMd().format(_trackedInfo!.submittedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.visibility_off_outlined, size: 16),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  s.tr(
                                    'Reporter Identity: Protected / Anonymous',
                                    'هوية المبلّغ: محمية ومجهولة بالكامل',
                                  ),
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_trackingSearched)
                  EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: s.tr(
                      'No complaint found for that tracking reference',
                      'لم يتم العثور على شكوى بهذا الرقم المرجعي',
                    ),
                  ),
              ],
            ),

            // TAB 3: Authorized Oversight Queue (ONLY rendered for authorized Super Admin)
            if (canReviewQueue)
              _buildAuthorizedQueueTab(context),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorizedQueueTab(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);

    if (_queueLoading) return const LoadingStateView();
    if (_queueError != null) {
      return ErrorStateView(
        error: _queueError!,
        onRetry: _loadAuthorizedQueue,
      );
    }
    final cases = _authorizedQueue;
    if (cases == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _loadAuthorizedQueue,
          icon: const Icon(Icons.shield_outlined),
          label: Text(
            s.tr(
              'Load Authorized Confidential Queue',
              'تحميل قائمة الشكاوى السرية المصرح بها',
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DemoModeBanner(visible: _queueDemoFallback),
        ...cases.map(
          (item) => Padding(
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
                            '${item.trackingReference} • ${item.category}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: s.tr(item.status.labelEn, item.status.labelAr),
                          backgroundColor: theme.colorScheme.secondaryContainer,
                          foregroundColor:
                              theme.colorScheme.onSecondaryContainer,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(item.description),
                    const SizedBox(height: 8),
                    Text(
                      item.statusNote,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
