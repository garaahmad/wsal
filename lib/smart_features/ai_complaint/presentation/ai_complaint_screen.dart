import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_exceptions.dart';
import '../../core/contracts/smart_providers.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../models/complaint_draft.dart';

/// Bilingual (Palestinian Arabic RTL & English LTR) AI Complaint Formatter UI.
///
/// Beneficiaries describe an issue in their own words, review the backend-formatted
/// structured draft, edit any field freely, and explicitly approve submission.
class AiComplaintScreen extends ConsumerStatefulWidget {
  const AiComplaintScreen({super.key});

  @override
  ConsumerState<AiComplaintScreen> createState() => _AiComplaintScreenState();
}

class _AiComplaintScreenState extends ConsumerState<AiComplaintScreen> {
  final _inputController = TextEditingController();
  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _organizationController = TextEditingController();
  final _requestedActionController = TextEditingController();

  ComplaintDraft? _draft;
  ComplaintUrgency _urgency = ComplaintUrgency.medium;
  bool _approved = false;
  bool _isFormatting = false;
  bool _isSubmitting = false;
  String? _errorBanner;
  String? _successBanner;
  TextDirection _inputDirection = TextDirection.ltr;

  static const String _palestinianArabicSample =
      'احنا عيلة من ٦ أفراد في مركز إيواء الشاطئ، صارلنا أسبوع بدون مياه صالحة للشرب وفي عنا طفل رضيع بحاجة لحليب وأدوية ضرورية.';
  static const String _englishSample =
      'Our family of 6 at Al-Shati shelter has had no clean drinking water for five days and our infant needs formula and fever medication.';

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_updateDirection);
  }

  @override
  void dispose() {
    _inputController.removeListener(_updateDirection);
    _inputController.dispose();
    _titleController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _organizationController.dispose();
    _requestedActionController.dispose();
    super.dispose();
  }

  void _updateDirection() {
    final next = ArabicTextUtils.detectTextDirection(_inputController.text);
    if (next != _inputDirection && mounted) {
      setState(() => _inputDirection = next);
    }
  }

  Future<void> _formatWithBackendAi() async {
    setState(() {
      _isFormatting = true;
      _errorBanner = null;
      _successBanner = null;
    });

    try {
      final repo = ref.read(aiComplaintRepositoryProvider);
      final draft = await repo.formatComplaint(
        rawDescription: _inputController.text,
      );
      if (!mounted) return;
      _populateDraftEditors(draft);
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorBanner =
            'AI formatting service unavailable: ${error.message} You can retry or complete the manual draft below without losing your text.';
      });
    } finally {
      if (mounted) {
        setState(() => _isFormatting = false);
      }
    }
  }

  void _populateDraftEditors(ComplaintDraft draft) {
    setState(() {
      _draft = draft;
      _titleController.text = draft.title;
      _categoryController.text = draft.category;
      _descriptionController.text = draft.description;
      _organizationController.text = draft.suggestedResponsibleOrganization;
      _requestedActionController.text = draft.requestedAction;
      _urgency = draft.suggestedUrgency;
      _approved = false;
    });
  }

  void _openManualDraftFallback() {
    final raw = _inputController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _errorBanner = 'Enter your issue description before creating a draft.';
      });
      return;
    }
    _populateDraftEditors(
      ComplaintDraft(
        title: '',
        category: '',
        description: raw,
        suggestedUrgency: ComplaintUrgency.medium,
        suggestedResponsibleOrganization: '',
        requestedAction: '',
        sourceText: raw,
        languageCode: ArabicTextUtils.detectLanguageCode(raw),
      ),
    );
    setState(() => _errorBanner = null);
  }

  Future<void> _submitApprovedDraft() async {
    final current = _draft;
    if (current == null) return;

    final edited = current.copyWith(
      title: _titleController.text,
      category: _categoryController.text,
      description: _descriptionController.text,
      suggestedUrgency: _urgency,
      suggestedResponsibleOrganization: _organizationController.text,
      requestedAction: _requestedActionController.text,
      isUserApproved: _approved,
    );

    setState(() {
      _isSubmitting = true;
      _errorBanner = null;
      _successBanner = null;
    });

    try {
      final repo = ref.read(aiComplaintRepositoryProvider);
      final result = await repo.submitApprovedComplaint(edited);
      if (!mounted) return;
      setState(() {
        _successBanner =
            '${result.message ?? "Submitted"} (Ref: ${result.referenceId})';
        _draft = null;
        _approved = false;
        _inputController.clear();
      });
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorBanner = error.message);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = _draft;
    final draftDirection = draft == null
        ? _inputDirection
        : (draft.languageCode.startsWith('ar')
              ? TextDirection.rtl
              : TextDirection.ltr);

    return Scaffold(
      appBar: AppBar(title: const Text('AI Complaint Formatter')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
              child: Padding(
                padding: const EdgeInsets.all(12),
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
                        'Describe your problem in Palestinian Arabic (اللهجة الفلسطينية) or English. '
                        'The backend AI structures your draft without inventing facts or deciding humanitarian eligibility.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('مثال بالعربية الفلسطينية'),
                  onPressed: () {
                    _inputController.text = _palestinianArabicSample;
                  },
                ),
                ActionChip(
                  label: const Text('English Example'),
                  onPressed: () {
                    _inputController.text = _englishSample;
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: _inputDirection,
              child: TextField(
                key: const Key('ai_complaint_input'),
                controller: _inputController,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Describe the problem / اوصف المشكلة بكلماتك',
                  hintText:
                      'Write in Palestinian Arabic or English...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('ai_format_button'),
                    onPressed: _isFormatting ? null : _formatWithBackendAi,
                    icon: _isFormatting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      _isFormatting
                          ? 'Formatting via Backend...'
                          : 'Format Complaint',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('manual_draft_fallback_button'),
                  onPressed: _isFormatting ? null : _openManualDraftFallback,
                  child: const Text('Manual Draft'),
                ),
              ],
            ),
            if (_errorBanner != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorBanner!,
                    key: const Key('ai_error_banner'),
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            ],
            if (_successBanner != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Colors.green.withValues(alpha: 0.14),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _successBanner!,
                    key: const Key('ai_success_banner'),
                  ),
                ),
              ),
            ],
            if (draft != null) ...[
              const SizedBox(height: 18),
              _buildDraftReviewCard(theme, draft, draftDirection),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDraftReviewCard(
    ThemeData theme,
    ComplaintDraft draft,
    TextDirection direction,
  ) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.edit_note),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Structured Draft — Review & Edit Before Approval',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Chip(label: Text(draft.languageCode)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              draft.advisoryNotice,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Directionality(
              textDirection: direction,
              child: Column(
                children: [
                  TextField(
                    key: const Key('draft_title_field'),
                    controller: _titleController,
                    decoration: const InputDecoration(
                      labelText: 'Complaint Title',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('draft_category_field'),
                          controller: _categoryController,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<ComplaintUrgency>(
                          key: const Key('draft_urgency_field'),
                          initialValue: _urgency,
                          decoration: const InputDecoration(
                            labelText: 'Suggested Urgency',
                            border: OutlineInputBorder(),
                          ),
                          items: ComplaintUrgency.values
                              .map(
                                (u) => DropdownMenuItem(
                                  value: u,
                                  child: Text(u.displayLabel),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _urgency = value);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('draft_description_field'),
                    controller: _descriptionController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Formatted Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('draft_organization_field'),
                    controller: _organizationController,
                    decoration: const InputDecoration(
                      labelText: 'Suggested Responsible Organization',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('draft_requested_action_field'),
                    controller: _requestedActionController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Requested Action',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const Key('draft_approval_checkbox'),
              contentPadding: EdgeInsets.zero,
              value: _approved,
              onChanged: (value) => setState(() => _approved = value ?? false),
              title: const Text(
                'I reviewed and approve this complaint draft. All facts are accurate.',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('submit_approved_complaint_button'),
              onPressed: (!_approved || _isSubmitting)
                  ? null
                  : _submitApprovedDraft,
              icon: const Icon(Icons.send),
              label: Text(
                _isSubmitting ? 'Submitting...' : 'Approve & Submit Complaint',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
