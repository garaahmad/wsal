import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../shared/feature_providers.dart';

/// Feature 3: Register a new need (category, urgency, description, supporting documents).
class RegisterNeedScreen extends ConsumerStatefulWidget {
  const RegisterNeedScreen({super.key});

  @override
  ConsumerState<RegisterNeedScreen> createState() => _RegisterNeedScreenState();
}

class _RegisterNeedScreenState extends ConsumerState<RegisterNeedScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();

  NeedCategory _category = NeedCategory.food;
  UrgencyLevel _urgency = UrgencyLevel.medium;
  final List<DocumentAttachment> _attachments = [];
  bool _isSubmitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickSupportingDocuments() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx'],
      );
      if (files.isEmpty || !mounted) return;
      setState(() {
        for (final file in files) {
          _attachments.add(
            DocumentAttachment(
              name: file.name,
              path: file.path,
              sizeBytes: file.lengthSync() ?? 0,
              mimeType: file.extension,
            ),
          );
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.s.tr(
                'Unable to open file picker on this device.',
                'تعذر فتح منتقي الملفات على هذا الجهاز.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _isSubmitting = true);

    try {
      final result = await ref
          .read(accessBridgeRepositoryProvider)
          .createNeed(
            category: _category,
            urgency: _urgency,
            description: _descriptionController.text.trim(),
            attachments: List<DocumentAttachment>.unmodifiable(_attachments),
          );

      ref.invalidate(needsListProvider);
      ref.invalidate(beneficiaryDashboardProvider);
      ref.invalidate(organizationDashboardProvider);
      ref.invalidate(shelterManagerDashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.s.tr(
                'Need ${result.data.referenceCode} registered successfully.',
                'تم تسجيل الاحتياج ${result.data.referenceCode} بنجاح.',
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
        title: Text(s.tr('Register a New Need', 'تسجيل احتياج جديد')),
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
                      s.tr('Category', 'فئة الاحتياج'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<NeedCategory>(
                      key: const Key('need_category_dropdown'),
                      initialValue: _category,
                      isExpanded: true,
                      items: NeedCategory.values
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(s.tr(c.labelEn, c.labelAr)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.tr('Urgency Level', 'مستوى الأولوية'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<UrgencyLevel>(
                      segments: UrgencyLevel.values
                          .map(
                            (u) => ButtonSegment<UrgencyLevel>(
                              value: u,
                              label: Text(
                                s.tr(u.labelEn, u.labelAr),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      selected: {_urgency},
                      onSelectionChanged: (set) {
                        if (set.isNotEmpty) {
                          setState(() => _urgency = set.first);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('need_description_field'),
                      controller: _descriptionController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: s.tr('Need Description *', 'وصف الاحتياج *'),
                        hintText: s.tr(
                          'Describe quantities, household members affected, or medical/accessibility details...',
                          'اشرح الكمية أو أفراد الأسرة المعنيين أو التفاصيل الطبية أو الإتاحة...',
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().length < 10) {
                          return s.tr(
                            'Please provide at least 10 characters describing the need.',
                            'يرجى كتابة وصف لا يقل عن 10 أحرف لتوضيح الاحتياج.',
                          );
                        }
                        return null;
                      },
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr(
                              'Supporting Documents (optional)',
                              'المستندات الداعمة (اختياري)',
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('need_attach_btn'),
                          onPressed: _pickSupportingDocuments,
                          icon: const Icon(Icons.upload_file_rounded, size: 18),
                          label: Text(s.tr('Attach File', 'إرفاق ملف')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_attachments.isEmpty)
                      Text(
                        s.tr(
                          'Attach prescriptions, medical reports, or shelter verification letters (PDF, JPG, PNG).',
                          'يمكن إرفاق الوصفات الطبية أو التقارير أو كتب التوثيق (PDF, JPG, PNG).',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      ..._attachments.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final doc = entry.value;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.description_outlined),
                          title: Text(doc.name),
                          subtitle: Text(doc.formattedSize),
                          trailing: IconButton(
                            tooltip: s.tr('Remove attachment', 'حذف المرفق'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () =>
                                setState(() => _attachments.removeAt(idx)),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('need_submit_btn'),
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(s.tr('Submit Need Request', 'إرسال طلب الاحتياج')),
            ),
          ],
        ),
      ),
    );
  }
}
