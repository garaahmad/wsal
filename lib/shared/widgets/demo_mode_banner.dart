import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';

/// Clearly visible banner displayed whenever data is served from the
/// non-production Demo Fallback because live backend API endpoints are unreachable.
class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({super.key, this.visible = true});

  final bool visible;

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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
