import '../../core/utils/json_parsing.dart';

/// Per-sector breakdown comparing **actual delivered aid** against **planned aid**.
class AidSectorMetric {
  const AidSectorMetric({
    required this.sector,
    required this.deliveredUnits,
    required this.plannedUnits,
  });

  final String sector;

  /// Actual verified aid already delivered to beneficiaries.
  final int deliveredUnits;

  /// Scheduled / planned aid NOT yet delivered (kept strictly separate from delivered).
  final int plannedUnits;

  double get deliveryCompletionRate {
    if (plannedUnits <= 0) return deliveredUnits > 0 ? 1.0 : 0.0;
    return (deliveredUnits / plannedUnits).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'sector': sector,
      'delivered_units': deliveredUnits,
      'planned_units': plannedUnits,
    };
  }

  factory AidSectorMetric.fromJson(Map<String, dynamic> json) {
    return AidSectorMetric(
      sector: SmartJson.requireString(
        json,
        'sector',
        aliases: const ['category', 'name'],
        context: 'aid_sector_metric',
      ),
      deliveredUnits: SmartJson.optionalInt(
        json,
        'delivered_units',
        aliases: const ['actual_delivered', 'delivered'],
      ),
      plannedUnits: SmartJson.optionalInt(
        json,
        'planned_units',
        aliases: const ['planned', 'scheduled_units'],
      ),
    );
  }
}

/// Data quality breakdown for humanitarian operational governance.
class DataQualityMetrics {
  const DataQualityMetrics({
    required this.completenessRate,
    required this.verifiedRecords,
    required this.recordsWithMissingFields,
    required this.pendingOcrReviews,
  });

  /// Ratio in `[0.0, 1.0]` representing field completeness across records.
  final double completenessRate;
  final int verifiedRecords;
  final int recordsWithMissingFields;
  final int pendingOcrReviews;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'completeness_rate': completenessRate,
      'verified_records': verifiedRecords,
      'records_with_missing_fields': recordsWithMissingFields,
      'pending_ocr_reviews': pendingOcrReviews,
    };
  }

  factory DataQualityMetrics.fromJson(Map<String, dynamic> json) {
    return DataQualityMetrics(
      completenessRate: SmartJson.optionalDouble(
        json,
        'completeness_rate',
        aliases: const ['score', 'quality_score'],
      ).clamp(0.0, 1.0),
      verifiedRecords: SmartJson.optionalInt(
        json,
        'verified_records',
        aliases: const ['complete_records'],
      ),
      recordsWithMissingFields: SmartJson.optionalInt(
        json,
        'records_with_missing_fields',
        aliases: const ['incomplete_records'],
      ),
      pendingOcrReviews: SmartJson.optionalInt(json, 'pending_ocr_reviews'),
    );
  }
}

/// Complete AccessBridge Coverage Analytics report.
///
/// Explicitly separates **actual delivered aid** from **planned aid** so field
/// coordinators and organizations never conflate scheduled distributions with
/// verified humanitarian deliveries.
class CoverageAnalyticsReport {
  const CoverageAnalyticsReport({
    required this.registeredFamilies,
    required this.coveredNeeds,
    required this.uncoveredNeeds,
    required this.actualDeliveredAidTotal,
    required this.plannedAidTotal,
    required this.aidBySector,
    required this.potentialDuplicateBeneficiaries,
    required this.potentialRepeatedAid,
    required this.dataQuality,
    required this.generatedAt,
    this.isFromCache = false,
  });

  final int registeredFamilies;
  final int coveredNeeds;
  final int uncoveredNeeds;
  final int actualDeliveredAidTotal;
  final int plannedAidTotal;
  final List<AidSectorMetric> aidBySector;
  final int potentialDuplicateBeneficiaries;
  final int potentialRepeatedAid;
  final DataQualityMetrics dataQuality;
  final DateTime generatedAt;
  final bool isFromCache;

  int get totalNeeds => coveredNeeds + uncoveredNeeds;

  int get totalPotentialDuplicates =>
      potentialDuplicateBeneficiaries + potentialRepeatedAid;

  double get needsCoverageRate =>
      totalNeeds == 0 ? 0.0 : (coveredNeeds / totalNeeds).clamp(0.0, 1.0);

  CoverageAnalyticsReport copyWith({bool? isFromCache}) {
    return CoverageAnalyticsReport(
      registeredFamilies: registeredFamilies,
      coveredNeeds: coveredNeeds,
      uncoveredNeeds: uncoveredNeeds,
      actualDeliveredAidTotal: actualDeliveredAidTotal,
      plannedAidTotal: plannedAidTotal,
      aidBySector: aidBySector,
      potentialDuplicateBeneficiaries: potentialDuplicateBeneficiaries,
      potentialRepeatedAid: potentialRepeatedAid,
      dataQuality: dataQuality,
      generatedAt: generatedAt,
      isFromCache: isFromCache ?? this.isFromCache,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'registered_families': registeredFamilies,
      'covered_needs': coveredNeeds,
      'uncovered_needs': uncoveredNeeds,
      'actual_delivered_aid_total': actualDeliveredAidTotal,
      'planned_aid_total': plannedAidTotal,
      'aid_by_sector': aidBySector.map((s) => s.toJson()).toList(),
      'potential_duplicate_beneficiaries': potentialDuplicateBeneficiaries,
      'potential_repeated_aid': potentialRepeatedAid,
      'data_quality': dataQuality.toJson(),
      'generated_at': generatedAt.toUtc().toIso8601String(),
    };
  }

  factory CoverageAnalyticsReport.fromBackendJson(
    Map<String, dynamic> json, {
    bool isFromCache = false,
  }) {
    final container = json['data'] is Map
        ? SmartJson.asMap(json['data'], context: 'coverage_analytics')
        : json;

    final rawSectors =
        container['aid_by_sector'] ??
        container['aid_distribution'] ??
        const <dynamic>[];
    final sectors = rawSectors is List
        ? rawSectors
              .map(
                (item) => AidSectorMetric.fromJson(
                  SmartJson.asMap(item, context: 'aid_sector_metric'),
                ),
              )
              .toList(growable: false)
        : const <AidSectorMetric>[];

    final sumDelivered = sectors.fold<int>(
      0,
      (sum, item) => sum + item.deliveredUnits,
    );
    final sumPlanned = sectors.fold<int>(
      0,
      (sum, item) => sum + item.plannedUnits,
    );

    final qualityRaw = container['data_quality'];
    final quality = qualityRaw is Map
        ? DataQualityMetrics.fromJson(Map<String, dynamic>.from(qualityRaw))
        : const DataQualityMetrics(
            completenessRate: 0.0,
            verifiedRecords: 0,
            recordsWithMissingFields: 0,
            pendingOcrReviews: 0,
          );

    return CoverageAnalyticsReport(
      registeredFamilies: SmartJson.optionalInt(
        container,
        'registered_families',
      ),
      coveredNeeds: SmartJson.optionalInt(container, 'covered_needs'),
      uncoveredNeeds: SmartJson.optionalInt(container, 'uncovered_needs'),
      actualDeliveredAidTotal: SmartJson.optionalInt(
        container,
        'actual_delivered_aid_total',
        aliases: const ['delivered_aid_total'],
        fallback: sumDelivered,
      ),
      plannedAidTotal: SmartJson.optionalInt(
        container,
        'planned_aid_total',
        aliases: const ['scheduled_aid_total'],
        fallback: sumPlanned,
      ),
      aidBySector: sectors,
      potentialDuplicateBeneficiaries: SmartJson.optionalInt(
        container,
        'potential_duplicate_beneficiaries',
      ),
      potentialRepeatedAid: SmartJson.optionalInt(
        container,
        'potential_repeated_aid',
      ),
      dataQuality: quality,
      generatedAt:
          SmartJson.optionalDateTime(container, 'generated_at') ??
          DateTime.now().toUtc(),
      isFromCache: isFromCache,
    );
  }
}
