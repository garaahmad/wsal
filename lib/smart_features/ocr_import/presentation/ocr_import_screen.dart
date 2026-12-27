import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_exceptions.dart';
import '../../core/contracts/smart_providers.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../duplicate_detection/presentation/duplicate_warning_card.dart';
import '../models/ocr_document_models.dart';

/// Gemini AI Document Intelligence Mobile Screen.
///
/// Supports:
/// - Camera capture, gallery image upload, and multi-page PDF selection.
/// - Explicit consent confirmation before external backend Gemini processing.
/// - Extraction progress, failure, and retry states.
/// - Multi-record structured data preview with page/row provenance, model
///   confidence badges (explicitly distinguished from verified facts),
///   missing/ambiguous field indicators, and extraction warnings.
/// - Per-record field editing via `PATCH /api/v1/ocr/jobs/{job_id}/records/{record_id}`.
/// - Duplicate warnings review (never auto-merged).
/// - Transactional approval (`POST .../approve`) and cancellation (`POST .../cancel`).
class OcrImportScreen extends ConsumerStatefulWidget {
  const OcrImportScreen({super.key});

  @override
  ConsumerState<OcrImportScreen> createState() => _OcrImportScreenState();
}

class _OcrImportScreenState extends ConsumerState<OcrImportScreen> {
  PickedDocument? _selectedDocument;
  OcrJobExtractionResult? _job;
  String? _documentHint;
  bool _consentConfirmed = false;

  // Per-record field text controllers: recordId -> (fieldKey -> controller)
  final Map<String, Map<String, TextEditingController>> _recordControllers =
      <String, Map<String, TextEditingController>>{};

  bool _isExtracting = false;
  bool _isSavingRecord = false;
  bool _isApproving = false;
  bool _humanApproved = false;
  bool _duplicatesAcknowledged = false;
  bool _permissionPermanentlyDenied = false;
  String? _errorBanner;
  String? _successBanner;

  @override
  void dispose() {
    _disposeRecordControllers();
    super.dispose();
  }

  void _disposeRecordControllers() {
    for (final fieldMap in _recordControllers.values) {
      for (final controller in fieldMap.values) {
        controller.dispose();
      }
    }
    _recordControllers.clear();
  }

  void _initControllersForRecords(List<OcrExtractedRecord> records) {
    _disposeRecordControllers();
    for (final record in records) {
      final values = record.fields.toDisplayStringMap();
      _recordControllers[record.recordId] = <String, TextEditingController>{
        for (final key in OcrRecordFields.canonicalKeys)
          key: TextEditingController(text: values[key] ?? ''),
      };
    }
  }

  Future<void> _pickDocument(
    Future<PickedDocument?> Function() pickerAction,
  ) async {
    setState(() {
      _errorBanner = null;
      _successBanner = null;
      _permissionPermanentlyDenied = false;
    });
    try {
      final doc = await pickerAction();
      if (!mounted || doc == null) return;
      _disposeRecordControllers();
      setState(() {
        _selectedDocument = doc;
        _job = null;
        _humanApproved = false;
        _duplicatesAcknowledged = false;
      });
    } on SmartPermissionException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorBanner = error.message;
        _permissionPermanentlyDenied = error.isPermanentlyDenied;
      });
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorBanner = error.message);
    }
  }

  Future<void> _runGeminiExtraction() async {
    final doc = _selectedDocument;
    if (doc == null) return;

    setState(() {
      _isExtracting = true;
      _errorBanner = null;
      _successBanner = null;
    });

    try {
      final repo = ref.read(ocrImportRepositoryProvider);
      final result = await repo.uploadAndExtract(
        doc,
        consentConfirmed: _consentConfirmed,
        documentHint: _documentHint,
      );
      if (!mounted) return;
      _initControllersForRecords(result.records);
      setState(() {
        _job = result;
        _humanApproved = false;
        _duplicatesAcknowledged = false;
      });
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorBanner =
            'Gemini extraction failed: ${error.message} You can retry without re-picking the file.';
      });
    } finally {
      if (mounted) setState(() => _isExtracting = false);
    }
  }

  Future<void> _saveRecordEdits(
    OcrExtractedRecord record, {
    bool excludeFromImport = false,
  }) async {
    final job = _job;
    if (job == null) return;
    final controllers = _recordControllers[record.recordId];
    if (controllers == null) return;

    setState(() {
      _isSavingRecord = true;
      _errorBanner = null;
    });

    try {
      final fieldsPayload = <String, dynamic>{};
      for (final entry in controllers.entries) {
        final raw = entry.value.text.trim();
        if (entry.key == 'family_size') {
          fieldsPayload[entry.key] = raw.isEmpty ? null : int.tryParse(raw);
        } else {
          fieldsPayload[entry.key] = raw.isEmpty ? null : raw;
        }
      }

      final repo = ref.read(ocrImportRepositoryProvider);
      final updated = await repo.updateExtractedRecord(
        jobId: job.jobId,
        recordId: record.recordId,
        fields: fieldsPayload,
        markVerified: !excludeFromImport,
        excludeFromImport: excludeFromImport,
      );

      if (!mounted) return;
      final refreshedRecords = job.records
          .map((item) => item.recordId == updated.recordId ? updated : item)
          .toList(growable: false);
      setState(() {
        _job = job.copyWith(records: refreshedRecords);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            excludeFromImport
                ? 'Record excluded from import.'
                : 'Record edits saved and duplicate checks refreshed.',
          ),
        ),
      );
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorBanner = 'Failed to save edits: ${error.message}');
    } finally {
      if (mounted) setState(() => _isSavingRecord = false);
    }
  }

  Future<void> _approveImport() async {
    final job = _job;
    if (job == null) return;

    setState(() {
      _isApproving = true;
      _errorBanner = null;
      _successBanner = null;
    });

    try {
      final repo = ref.read(ocrImportRepositoryProvider);
      final approval = await repo.approveJobImport(
        job: job,
        humanApproved: _humanApproved,
        duplicateWarningsAcknowledged: _duplicatesAcknowledged,
      );
      if (!mounted) return;
      _disposeRecordControllers();
      setState(() {
        _successBanner =
            'Imported ${approval.importedCount} human-approved record(s) transactionally '
            '(Job ${approval.jobId}, source file purged: ${approval.documentPurged}).';
        _job = null;
        _selectedDocument = null;
        _humanApproved = false;
        _duplicatesAcknowledged = false;
      });
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorBanner = error.message);
    } finally {
      if (mounted) setState(() => _isApproving = false);
    }
  }

  Future<void> _cancelJob() async {
    final job = _job;
    if (job == null) return;

    setState(() {
      _isApproving = true;
      _errorBanner = null;
    });

    try {
      final repo = ref.read(ocrImportRepositoryProvider);
      final cancelled = await repo.cancelJob(job.jobId);
      if (!mounted) return;
      _disposeRecordControllers();
      setState(() {
        _job = null;
        _humanApproved = false;
        _duplicatesAcknowledged = false;
        _successBanner =
            'Cancelled job ${cancelled.jobId} and purged uploaded document.';
      });
    } on SmartFeatureException catch (error) {
      if (!mounted) return;
      setState(() => _errorBanner = error.message);
    } finally {
      if (mounted) setState(() => _isApproving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picker = ref.read(documentPickerServiceProvider);
    final job = _job;

    return Scaffold(
      appBar: AppBar(title: const Text('Gemini AI Document Import')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.4),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Upload humanitarian lists, tables, or scanned Arabic/English documents to the '
                  'backend Google Gemini Document Intelligence service. Extracted records are NEVER '
                  'auto-imported and model confidence is strictly separated from verified facts.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('ocr_pick_camera_button'),
                  onPressed: _isExtracting
                      ? null
                      : () => _pickDocument(picker.captureImageFromCamera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Camera'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('ocr_pick_gallery_button'),
                  onPressed: _isExtracting
                      ? null
                      : () => _pickDocument(picker.pickImageFromGallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('ocr_pick_pdf_button'),
                  onPressed: _isExtracting
                      ? null
                      : () => _pickDocument(picker.pickPdfDocument),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('PDF Picker'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _documentHint,
              decoration: const InputDecoration(
                labelText: 'Document Category Hint (Optional)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Auto-detect with Gemini'),
                ),
                for (final docType in OcrDocumentType.values.where(
                  (d) => d != OcrDocumentType.unknown,
                ))
                  DropdownMenuItem<String?>(
                    value: docType.wireValue,
                    child: Text(docType.displayLabel),
                  ),
              ],
              onChanged: _isExtracting
                  ? null
                  : (value) => setState(() => _documentHint = value),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const Key('ocr_ai_consent_checkbox'),
              contentPadding: EdgeInsets.zero,
              value: _consentConfirmed,
              onChanged: _isExtracting
                  ? null
                  : (value) => setState(() => _consentConfirmed = value ?? false),
              title: const Text(
                'Appropriate consent has been obtained to send this document to the backend Gemini AI extraction service.',
              ),
            ),
            if (_selectedDocument != null) ...[
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        _selectedDocument!.isPdf
                            ? Icons.picture_as_pdf
                            : Icons.image_outlined,
                      ),
                      title: Text(_selectedDocument!.fileName),
                      subtitle: Text(
                        '${_selectedDocument!.mimeType} • '
                        '${(_selectedDocument!.sizeBytes / 1024).toStringAsFixed(1)} KB',
                      ),
                      trailing: FilledButton(
                        key: const Key('ocr_upload_button'),
                        onPressed: (_isExtracting || !_consentConfirmed)
                            ? null
                            : _runGeminiExtraction,
                        child: Text(
                          _isExtracting ? 'Extracting...' : 'Extract with Gemini',
                        ),
                      ),
                    ),
                    if (_isExtracting)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LinearProgressIndicator(),
                            SizedBox(height: 6),
                            Text(
                              'Uploading and analyzing document via backend Gemini engine...',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (_errorBanner != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _errorBanner!,
                        key: const Key('ocr_error_banner'),
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (_selectedDocument != null && _consentConfirmed)
                            OutlinedButton.icon(
                              key: const Key('ocr_retry_button'),
                              onPressed: _isExtracting
                                  ? null
                                  : _runGeminiExtraction,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Retry Extraction'),
                            ),
                          if (_permissionPermanentlyDenied)
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(smartPermissionGatewayProvider)
                                  .openDeviceSettings(),
                              child: const Text('Open App Settings'),
                            ),
                        ],
                      ),
                    ],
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
                    key: const Key('ocr_success_banner'),
                  ),
                ),
              ),
            ],
            if (job != null) ...[
              const SizedBox(height: 16),
              _buildJobReviewSection(theme, job),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildJobReviewSection(
    ThemeData theme,
    OcrJobExtractionResult job,
  ) {
    final allDuplicates = job.allDuplicateWarnings;
    final hasDuplicates = allDuplicates.isNotEmpty;
    final canApprove =
        _humanApproved &&
        (!hasDuplicates || _duplicatesAcknowledged) &&
        !_isApproving &&
        job.records.any((r) => !r.isExcluded);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Extracted Job: ${job.documentType.displayLabel}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Chip(label: Text(job.modelUsed)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  job.confidenceDisclaimer,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (job.extractionWarnings.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final warn in job.extractionWarnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Warning: $warn',
                        style: TextStyle(
                          color: Colors.amber.shade900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < job.records.length; i++) ...[
          _buildRecordCard(theme, job.records[i], i + 1),
          const SizedBox(height: 12),
        ],
        if (hasDuplicates)
          CheckboxListTile(
            key: const Key('ocr_duplicate_ack_checkbox'),
            contentPadding: EdgeInsets.zero,
            value: _duplicatesAcknowledged,
            onChanged: (value) =>
                setState(() => _duplicatesAcknowledged = value ?? false),
            title: const Text(
              'I reviewed all duplicate warnings above (records will NOT be auto-merged).',
            ),
          ),
        CheckboxListTile(
          key: const Key('ocr_review_confirm_checkbox'),
          contentPadding: EdgeInsets.zero,
          value: _humanApproved,
          onChanged: (value) =>
              setState(() => _humanApproved = value ?? false),
          title: const Text(
            'I reviewed and verified each extracted record and approve transactional import.',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('ocr_cancel_job_button'),
                onPressed: _isApproving ? null : _cancelJob,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Cancel & Purge'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                key: const Key('ocr_import_button'),
                onPressed: canApprove ? _approveImport : null,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  _isApproving ? 'Importing...' : 'Approve & Import',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecordCard(
    ThemeData theme,
    OcrExtractedRecord record,
    int index,
  ) {
    final controllers = _recordControllers[record.recordId] ?? const {};
    final rowLabel = record.sourceRow != null ? ' • Row ${record.sourceRow}' : '';

    return Card(
      key: Key('ocr_record_card_${record.recordId}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Record #$index (Page ${record.sourcePage}$rowLabel)',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Chip(label: Text(record.verificationState.displayLabel)),
              ],
            ),
            if (record.missingFields.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  const Text(
                    'Missing:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  for (final field in record.missingFields)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(field, style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
            ],
            if (record.ambiguousFields.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(
                    'Ambiguous:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber.shade900,
                    ),
                  ),
                  for (final field in record.ambiguousFields)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      side: BorderSide(color: Colors.amber.shade700),
                      label: Text(field, style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
            ],
            if (record.extractionWarnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final w in record.extractionWarnings)
                Text(
                  '• $w',
                  style: TextStyle(color: Colors.amber.shade900, fontSize: 12),
                ),
            ],
            if (record.duplicateWarnings.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final dup in record.duplicateWarnings)
                DuplicateWarningCard(warning: dup, compact: true),
            ],
            const SizedBox(height: 10),
            for (final fieldKey in OcrRecordFields.canonicalKeys) ...[
              _buildEditableField(
                record: record,
                fieldKey: fieldKey,
                controller: controllers[fieldKey],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _isSavingRecord
                      ? null
                      : () => _saveRecordEdits(
                          record,
                          excludeFromImport: !record.isExcluded,
                        ),
                  child: Text(record.isExcluded ? 'Restore' : 'Exclude'),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: Key('ocr_save_record_${record.recordId}'),
                  onPressed: _isSavingRecord
                      ? null
                      : () => _saveRecordEdits(record),
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Save & Re-check'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditableField({
    required OcrExtractedRecord record,
    required String fieldKey,
    required TextEditingController? controller,
  }) {
    if (controller == null) return const SizedBox.shrink();
    final conf = record.fieldConfidence[fieldKey];
    final isAmbiguous = record.ambiguousFields.contains(fieldKey);
    final isVerified = record.verifiedFields.contains(fieldKey);
    final helper = isVerified
        ? 'Human verified'
        : (conf != null
              ? 'Model confidence (unverified): ${(conf * 100).round()}%'
              : 'Not extracted (null)');

    return Directionality(
      textDirection: ArabicTextUtils.detectTextDirection(controller.text),
      child: TextField(
        key: Key('ocr_field_${record.recordId}_$fieldKey'),
        controller: controller,
        keyboardType: fieldKey == 'family_size'
            ? TextInputType.number
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: OcrRecordFields.fieldLabels[fieldKey] ?? fieldKey,
          helperText: helper,
          errorText: isAmbiguous ? 'Flagged as ambiguous by Gemini — verify' : null,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }
}
