import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/section_header.dart';

/// Field Worker Dashboard (aligned with Core Agent's `UserRole.fieldWorker`).
class FieldWorkerDashboardScreen extends ConsumerWidget {
  const FieldWorkerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr('Field Operations Hub', 'مركز العمليات الميدانية'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Verify beneficiary QR tokens, register displaced families on-site, log urgent needs, and locate authorized service points.',
                    'تحقق من رموز QR للمستفيدين، وسجّل الأسر ميدانياً، ووثّق الاحتياجات العاجلة.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [
            MetricTileCard(
              label: s.tr('Scan Beneficiary QR', 'مسح رمز QR'),
              value: 'QR',
              icon: Icons.qr_code_scanner_rounded,
              onTap: () => context.push('/qr/scan'),
            ),
            MetricTileCard(
              label: s.tr('Register Family', 'تسجيل أسرة'),
              value: '+',
              icon: Icons.how_to_reg_outlined,
              accentColor: const Color(0xFF1E7E4E),
              onTap: () => context.push('/register-beneficiary'),
            ),
            MetricTileCard(
              label: s.tr('Urgent Needs', 'الاحتياجات'),
              value: '!',
              icon: Icons.inventory_2_outlined,
              accentColor: const Color(0xFFD97706),
              onTap: () => context.push('/needs'),
            ),
            MetricTileCard(
              label: s.map,
              value: 'OSM',
              icon: Icons.map_outlined,
              accentColor: const Color(0xFF1565C0),
              onTap: () => context.push('/map'),
            ),
          ],
        ),
      ],
    );
  }
}
