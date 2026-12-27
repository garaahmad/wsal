import 'package:material_ui/material_ui.dart';

import '../../features/shared/localization/feature_strings.dart';

/// Clearly visible banner displayed whenever data is served from the
/// non-production Integration Preview Adapter because a backend endpoint is
/// not yet reachable. Strictly disabled in production.
class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({
    super.key,
    this.visible = true,
    this.endpointNotice,
  });

  final bool visible;
  final String? endpointNotice;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final s = context.s;
    final theme = Theme.of(context);

    return Semantics(
      label: s.demoBannerTitle,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.science_outlined,
              color: Color(0xFFB45309),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.demoBannerTitle,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: const Color(0xFF92400E),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.demoBannerSubtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF78350F),
                    ),
                  ),
                  if (endpointNotice != null && endpointNotice!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      endpointNotice!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF92400E),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
