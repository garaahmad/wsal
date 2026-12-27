import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/duplicate_warning.dart';
import 'duplicate_warning_card.dart';

/// Dedicated Duplicate Detection & Review Center.
class DuplicateReviewScreen extends ConsumerStatefulWidget {
  const DuplicateReviewScreen({super.key});

  @override
  ConsumerState<DuplicateReviewScreen> createState() =>
      _DuplicateReviewScreenState();
}

class _DuplicateReviewScreenState extends ConsumerState<DuplicateReviewScreen> {
  List<DuplicateWarning> _warnings = const <DuplicateWarning>[];
  DuplicateWarningType? _filterType;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadWarnings();
  }

  Future<void> _loadWarnings() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(duplicateDetectionRepositoryProvider);
      final warnings = await repo.fetchWarnings();
      if (!mounted) return;
      setState(() {
        _warnings = warnings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load duplicate warnings: $error';
        _loading = false;
      });
    }
  }

  Future<void> _updateReview(
    DuplicateWarning warning,
    DuplicateReviewStatus status,
  ) async {
    final repo = ref.read(duplicateDetectionRepositoryProvider);
    final updated = await repo.submitReviewDecision(
      warning: warning,
      newStatus: status,
    );
    if (!mounted) return;
    setState(() {
      _warnings = _warnings
          .map((item) => item.id == updated.id ? updated : item)
          .toList(growable: false);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Review updated to "${status.displayLabel}". No records were merged.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filterType == null
        ? _warnings
        : _warnings
              .where((w) => w.warningType == _filterType)
              .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Duplicate Detection Review'),
        actions: [
          IconButton(
            onPressed: _loadWarnings,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _filterType == null,
                  onSelected: (_) => setState(() => _filterType = null),
                ),
                FilterChip(
                  label: const Text('Duplicate Beneficiaries'),
                  selected:
                      _filterType == DuplicateWarningType.duplicateBeneficiary,
                  onSelected: (_) => setState(
                    () => _filterType =
                        DuplicateWarningType.duplicateBeneficiary,
                  ),
                ),
                FilterChip(
                  label: const Text('Repeated Aid'),
                  selected: _filterType == DuplicateWarningType.repeatedAid,
                  onSelected: (_) => setState(
                    () => _filterType = DuplicateWarningType.repeatedAid,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : visible.isEmpty
                ? const Center(
                    child: Text('No duplicate warnings pending review.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final warning = visible[index];
                      return DuplicateWarningCard(
                        warning: warning,
                        onReviewStatusSelected: (status) =>
                            _updateReview(warning, status),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
