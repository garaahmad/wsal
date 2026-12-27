import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../shared/feature_providers.dart';

/// Feature 4: Create a service request across Healthcare, Education, Legal,
/// Psychological Support, Accessibility Services, and Other Humanitarian Services.
class CreateServiceRequestScreen extends ConsumerStatefulWidget {
  const CreateServiceRequestScreen({super.key, this.initialCategory});

  final ServiceRequestCategory? initialCategory;

  @override
  ConsumerState<CreateServiceRequestScreen> createState() =>
      _CreateServiceRequestScreenState();
}

class _CreateServiceRequestScreenState
    extends ConsumerState<CreateServiceRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  late ServiceRequestCategory _category;
  UrgencyLevel _urgency = UrgencyLevel.medium;
  final List<DocumentAttachment> _attachments = [];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory ?? ServiceRequestCategory.healthcare;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _attachDocuments() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (files.isEmpty || !mounted) return;
      setState(() {
        for (final f in files) {
          _attachments.add(
            DocumentAttachment(
              name: f.name,
              path: f.path,
              sizeBytes: f.lengthSync() ?? 0,
              mimeType: f.extension,
            ),
          );
        }
      });
    } catch (_) {
      // Handled silently on unsupported test platforms.
    }
  }

  Future<void> _submit() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _isSubmitting = true);

    try {
      final res = await ref
          .read(accessBridgeRepositoryProvider)
          .createServiceRequest(
            category: _category,
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim(),
            urgency: _urgency,
            attachments: List<DocumentAttachment>.unmodifiable(_attachments),
          );

      ref.invalidate(serviceRequestsProvider);
      ref.invalidate(beneficiaryDashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.s.tr(
                'Service request ${res.data.referenceCode} submitted.',
                'تم إرسال طلب الخدمة ${res.data.referenceCode} بنجاح.',
              ),
            ),
          ),
        );
        context.pop();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorMapper.fromObject(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('New Service Request', 'إنشاء طلب خدمة')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Service Category', 'نوع الخدمة'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ServiceRequestCategory.values.map((cat) {
                        return ChoiceChip(
                          selected: _category == cat,
                          label: Text(s.tr(cat.labelEn, cat.labelAr)),
                          onSelected: (_) => setState(() => _category = cat),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('sr_title_field'),
                      controller: _titleController,
                      decoration: InputDecoration(
                        labelText: s.tr('Request Subject *', 'عنوان الطلب *'),
                        hintText: s.tr(
                          'e.g., Pediatric consultation / Legal ID guidance',
                          'مثال: استشارة طبية / مساعدة استخراج أوراق ثبوتية',
                        ),
                      ),
                      validator: (v) => (v == null || v.trim().length < 4)
                          ? s.tr(
                              'Enter a clear request title (min 4 chars).',
                              'أدخل عنواناً واضحاً للطلب (4 أحرف على الأقل).',
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('sr_description_field'),
                      controller: _descriptionController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: s.tr(
                          'Detailed Description *',
                          'تفاصيل الطلب *',
                        ),
                      ),
                      validator: (v) => (v == null || v.trim().length < 10)
                          ? s.tr(
                              'Describe your request in at least 10 characters.',
                              'اشرح طلبك في 10 أحرف على الأقل.',
                            )
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.tr('Urgency', 'درجة الاستعجال'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<UrgencyLevel>(
                      segments: UrgencyLevel.values
                          .map(
                            (u) => ButtonSegment(
                              value: u,
                              label: Text(s.tr(u.labelEn, u.labelAr)),
                            ),
                          )
                          .toList(),
                      selected: {_urgency},
                      onSelectionChanged: (set) {
                        if (set.isNotEmpty) setState(() => _urgency = set.first);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr(
                              'Attachments (${_attachments.length})',
                              'المرفقات (${_attachments.length})',
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _attachDocuments,
                          icon: const Icon(Icons.attach_file_rounded, size: 18),
                          label: Text(s.tr('Attach', 'إرفاق')),
                        ),
                      ],
                    ),
                    ..._attachments.asMap().entries.map(
                      (e) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.insert_drive_file_outlined),
                        title: Text(e.value.name),
                        subtitle: Text(e.value.formattedSize),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () =>
                              setState(() => _attachments.removeAt(e.key)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('sr_submit_btn'),
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(s.tr('Submit Service Request', 'إرسال طلب الخدمة')),
            ),
          ],
        ),
      ),
    );
  }
}
