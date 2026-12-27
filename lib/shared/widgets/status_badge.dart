import 'package:material_ui/material_ui.dart';

import '../../features/shared/localization/feature_strings.dart';
import '../models/feature_models.dart';

/// High-contrast accessible badge for request statuses, urgencies, and categories.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  factory StatusBadge.fromRequestStatus(
    BuildContext context,
    RequestStatus status,
  ) {
    final s = context.s;
    final label = s.tr(status.labelEn, status.labelAr);
    return switch (status) {
      RequestStatus.submitted => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE3F2FD),
        foregroundColor: const Color(0xFF0D47A1),
        icon: Icons.send_outlined,
      ),
      RequestStatus.underReview => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFF8E1),
        foregroundColor: const Color(0xFF8D6E00),
        icon: Icons.hourglass_top_rounded,
      ),
      RequestStatus.referred => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFEDE7F6),
        foregroundColor: const Color(0xFF4527A0),
        icon: Icons.forward_to_inbox_outlined,
      ),
      RequestStatus.inProgress => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE0F2F1),
        foregroundColor: const Color(0xFF004D40),
        icon: Icons.sync_rounded,
      ),
      RequestStatus.fulfilled => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE8F5E9),
        foregroundColor: const Color(0xFF1B5E20),
        icon: Icons.check_circle_outline,
      ),
      RequestStatus.closed => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFECEFF1),
        foregroundColor: const Color(0xFF37474F),
        icon: Icons.lock_outline,
      ),
      RequestStatus.declined => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFEBEE),
        foregroundColor: const Color(0xFFB71C1C),
        icon: Icons.cancel_outlined,
      ),
    };
  }

  factory StatusBadge.fromUrgency(BuildContext context, UrgencyLevel urgency) {
    final s = context.s;
    final label = s.tr(urgency.labelEn, urgency.labelAr);
    return switch (urgency) {
      UrgencyLevel.low => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFECEFF1),
        foregroundColor: const Color(0xFF37474F),
      ),
      UrgencyLevel.medium => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE3F2FD),
        foregroundColor: const Color(0xFF0D47A1),
      ),
      UrgencyLevel.high => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFF3E0),
        foregroundColor: const Color(0xFFE65100),
        icon: Icons.priority_high_rounded,
      ),
      UrgencyLevel.critical => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFEBEE),
        foregroundColor: const Color(0xFFB71C1C),
        icon: Icons.warning_amber_rounded,
      ),
    };
  }

  factory StatusBadge.fromFieldVisitStatus(
    BuildContext context,
    FieldVisitStatus status,
  ) {
    final s = context.s;
    final label = s.tr(status.labelEn, status.labelAr);
    return switch (status) {
      FieldVisitStatus.pending => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFF8E1),
        foregroundColor: const Color(0xFF8D6E00),
      ),
      FieldVisitStatus.approved => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE8F5E9),
        foregroundColor: const Color(0xFF1B5E20),
      ),
      FieldVisitStatus.rejected => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFFFEBEE),
        foregroundColor: const Color(0xFFB71C1C),
      ),
      FieldVisitStatus.completed => StatusBadge(
        label: label,
        backgroundColor: const Color(0xFFE0F2F1),
        foregroundColor: const Color(0xFF004D40),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
