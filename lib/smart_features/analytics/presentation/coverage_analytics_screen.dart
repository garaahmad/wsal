import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/coverage_analytics.dart';

/// Mobile Coverage Analytics dashboard.
///
/// Visualizes:
/// - Registered families
/// - Covered vs. uncovered needs
/// - Aid distribution (strictly distinguishing **Actual Delivered Aid** from **Planned Aid**)
/// - Potential duplicates (beneficiaries & repeated aid)
/// - Data quality completeness & pending OCR reviews
class CoverageAnalyticsScreen extends ConsumerStatefulWidget {
  const CoverageAnalyticsScreen({super.key});

  @override
  ConsumerState<CoverageAnalyticsScreen> createState() =>
      _CoverageAnalyticsScreenState();
}

class _CoverageAnalyticsScreenState
    extends ConsumerState<CoverageAnalyticsScreen> {
  static const Color _deliveredColor = Color(0xFF0E7C66);
  static const Color _plannedColor = Color(0xFF4F6BED);
  static const Color _uncoveredColor = Color(0xFFD9534F);

  CoverageAnalyticsReport? _report;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(coverageAnalyticsRepositoryProvider);
      final report = await repo.fetchReport();
      if (!mounted) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load coverage analytics: $error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Coverage Analytics'),
        actions: [
          IconButton(
            onPressed: _loadReport,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || report == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error ?? 'No analytics available.'),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (report.isFromCache)
                    Card(
                      color: Colors.amber.withValues(alpha: 0.16),
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'Showing cached offline analytics snapshot.',
                        ),
                      ),
                    ),
                  _buildKpiGrid(theme, report),
                  const SizedBox(height: 16),
                  _buildDeliveredVsPlannedCard(theme, report),
                  const SizedBox(height: 16),
                  _buildNeedsCoverageCard(theme, report),
                  const SizedBox(height: 16),
                  _buildDuplicatesAndQualityCard(theme, report),
                ],
              ),
            ),
    );
  }

  Widget _buildKpiGrid(ThemeData theme, CoverageAnalyticsReport report) {
    final items = <({String label, String value, IconData icon, Color color})>[
      (
        label: 'Registered Families',
        value: '${report.registeredFamilies}',
        icon: Icons.family_restroom,
        color: theme.colorScheme.primary,
      ),
      (
        label: 'Covered Needs',
        value: '${report.coveredNeeds}',
        icon: Icons.check_circle_outline,
        color: _deliveredColor,
      ),
      (
        label: 'Uncovered Needs',
        value: '${report.uncoveredNeeds}',
        icon: Icons.report_problem_outlined,
        color: _uncoveredColor,
      ),
      (
        label: 'Potential Duplicates',
        value: '${report.totalPotentialDuplicates}',
        icon: Icons.content_copy,
        color: Colors.orange.shade800,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.55,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(item.icon, color: item.color, size: 22),
                Text(
                  item.value,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: item.color,
                  ),
                ),
                Text(
                  item.label,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDeliveredVsPlannedCard(
    ThemeData theme,
    CoverageAnalyticsReport report,
  ) {
    final sectors = report.aidBySector;
    final maxUnits = sectors.fold<int>(
      10,
      (prev, s) => max(prev, max(s.deliveredUnits, s.plannedUnits)),
    );

    return Card(
      key: const Key('analytics_delivered_vs_planned_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aid Distribution: Actual Delivered vs. Planned',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Delivered figures reflect verified distributions only; planned figures represent scheduled allocations not yet delivered.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _legendPill(
                  color: _deliveredColor,
                  label:
                      'Actual Delivered Aid: ${report.actualDeliveredAidTotal}',
                  filled: true,
                ),
                _legendPill(
                  color: _plannedColor,
                  label: 'Planned Aid (Undelivered): ${report.plannedAidTotal}',
                  filled: false,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (sectors.isEmpty)
              const Text('No sector aid breakdown reported yet.')
            else
              SizedBox(
                height: 210,
                child: BarChart(
                  BarChartData(
                    maxY: (maxUnits * 1.2).ceilToDouble(),
                    gridData: const FlGridData(show: true),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            final idx = value.toInt();
                            if (idx < 0 || idx >= sectors.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                sectors[idx].sector,
                                style: const TextStyle(fontSize: 11),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < sectors.length; i++)
                        BarChartGroupData(
                          x: i,
                          barsSpace: 6,
                          barRods: [
                            BarChartRodData(
                              toY: sectors[i].deliveredUnits.toDouble(),
                              color: _deliveredColor,
                              width: 14,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                            BarChartRodData(
                              toY: sectors[i].plannedUnits.toDouble(),
                              color: _plannedColor.withValues(alpha: 0.45),
                              borderSide: const BorderSide(
                                color: _plannedColor,
                                width: 1.5,
                              ),
                              width: 14,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNeedsCoverageCard(
    ThemeData theme,
    CoverageAnalyticsReport report,
  ) {
    final coveragePct = (report.needsCoverageRate * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Needs Coverage Ratio', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 130,
                  height: 130,
                  child: PieChart(
                    PieChartData(
                      centerSpaceRadius: 34,
                      sectionsSpace: 2,
                      sections: [
                        PieChartSectionData(
                          value: max(report.coveredNeeds.toDouble(), 0.01),
                          color: _deliveredColor,
                          title: '$coveragePct%',
                          radius: 28,
                          titleStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        PieChartSectionData(
                          value: max(report.uncoveredNeeds.toDouble(), 0.01),
                          color: _uncoveredColor,
                          title: '${100 - coveragePct}%',
                          radius: 28,
                          titleStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Covered Needs: ${report.coveredNeeds}',
                        style: const TextStyle(
                          color: _deliveredColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Uncovered Needs: ${report.uncoveredNeeds}',
                        style: const TextStyle(
                          color: _uncoveredColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total Registered Needs: ${report.totalNeeds}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDuplicatesAndQualityCard(
    ThemeData theme,
    CoverageAnalyticsReport report,
  ) {
    final qualityPct = (report.dataQuality.completenessRate * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Data Quality & Duplicate Risk',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Record Completeness Score'),
                Text(
                  '$qualityPct%',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: report.dataQuality.completenessRate),
            const SizedBox(height: 12),
            Text(
              'Verified Complete Records: ${report.dataQuality.verifiedRecords}',
            ),
            Text(
              'Records Missing Fields: ${report.dataQuality.recordsWithMissingFields}',
            ),
            Text(
              'Pending Manual OCR Reviews: ${report.dataQuality.pendingOcrReviews}',
            ),
            const Divider(height: 20),
            Text(
              'Possible Duplicate Beneficiaries: ${report.potentialDuplicateBeneficiaries}',
            ),
            Text(
              'Potential Repeated Aid Alerts: ${report.potentialRepeatedAid}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendPill({
    required Color color,
    required String label,
    required bool filled,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: filled ? color : color.withValues(alpha: 0.35),
            border: Border.all(color: color, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
