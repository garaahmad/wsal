import 'package:material_ui/material_ui.dart';

import '../models/duplicate_warning.dart';

/// Reusable widget displaying a backend duplicate beneficiary or repeated-aid warning.
///
/// Always emphasizes manual human verification and never provides auto-merge actions.
class DuplicateWarningCard extends StatelessWidget {
  const DuplicateWarningCard({
    super.key,
    required this.warning,
    this.onReviewStatusSelected,
    this.compact = false,
  });

  final DuplicateWarning warning;
  final void Function(DuplicateReviewStatus status)? onReviewStatusSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRepeatedAid =
        warning.warningType == DuplicateWarningType.repeatedAid;
    final accent = isRepeatedAid ? Colors.deepOrange : Colors.amber.shade800;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isRepeatedAid
                      ? Icons.volunteer_activism_outlined
                      : Icons.people_alt_outlined,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isRepeatedAid
                        ? 'Potential Repeated Aid Warning'
                        : 'Possible Duplicate Beneficiary Record',
                    style: theme.textTheme.titleSmall?.copyWith(color: accent),
                  ),
                ),
                Chip(
                  label: Text('${(warning.confidence * 100).round()}% match'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(warning.summary, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Chip(
                  avatar: const Icon(Icons.policy_outlined, size: 16),
                  label: Text('Status: ${warning.reviewStatus.displayLabel}'),
                ),
                const Chip(
                  avatar: Icon(Icons.block, size: 16),
                  label: Text('Manual Review Only — No Auto-Merge'),
                ),
              ],
            ),
            if (warning.matchingRecords.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Matching Records (${warning.matchingRecords.length})',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              for (final match in warning.matchingRecords)
                _buildMatchRow(theme, match),
            ],
            if (!compact && onReviewStatusSelected != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => onReviewStatusSelected!(
                      DuplicateReviewStatus.confirmedDistinct,
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Mark Distinct'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onReviewStatusSelected!(
                      DuplicateReviewStatus.flaggedDuplicate,
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 16),
                    label: const Text('Flag Duplicate'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => onReviewStatusSelected!(
                      DuplicateReviewStatus.escalated,
                    ),
                    icon: const Icon(Icons.supervisor_account_outlined, size: 16),
                    label: const Text('Escalate'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMatchRow(ThemeData theme, DuplicateMatchDetail match) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${match.displayName} (#${match.recordId})',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${(match.matchScore * 100).round()}%',
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
          if (match.shelterOrOrganization != null)
            Text(
              'Location / Org: ${match.shelterOrOrganization}',
              style: theme.textTheme.bodySmall,
            ),
          if (match.aidType != null || match.lastAidDate != null)
            Text(
              'Aid: ${match.aidType ?? "N/A"}'
              '${match.lastAidDate != null ? " • ${match.lastAidDate!.toIso8601String().split('T').first}" : ""}',
              style: theme.textTheme.bodySmall,
            ),
          if (match.matchedFields.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: match.matchedFields
                  .map(
                    (field) => Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(field, style: const TextStyle(fontSize: 11)),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }
}
