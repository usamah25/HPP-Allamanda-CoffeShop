import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/reports/domain/report_aggregator.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

CalculationRecord _rec({
  required String id,
  required String productId,
  required String productName,
  required DateTime period,
  required DateTime calculatedAt,
  required int material,
  required int labor,
  required int overhead,
  required int suggestedPrice,
}) {
  final total = material + labor + overhead;
  return CalculationRecord(
    id: id,
    workspaceId: 'ws-1',
    productId: productId,
    productName: productName,
    period: period,
    calculatedAt: calculatedAt,
    createdBy: 'u-1',
    yieldQty: Decimal.one,
    materialCost: Decimal.fromInt(material),
    laborCost: Decimal.fromInt(labor),
    overheadCost: Decimal.fromInt(overhead),
    totalCost: Decimal.fromInt(total),
    unitCost: Decimal.fromInt(total),
    capacityMode: CapacityMode.capacity,
    pricingMethod: PricingMethod.margin,
    pricingPercent: Decimal.fromInt(55),
    suggestedPrice: Decimal.fromInt(suggestedPrice),
    formulaVersion: 1,
    ingredients: const [],
    activities: const [],
    warnings: const [],
  );
}

void main() {
  group('ReportAggregator (US-603)', () {
    test('buildCostComposition picks latest revision per product in selected period and computes Decimal shares', () {
      final dec = DateTime(2026, 12, 1);
      final nov = DateTime(2026, 11, 1);

      final records = [
        // Earlier revision in Dec (must be superseded by calc-2)
        _rec(
          id: 'calc-1',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: dec,
          calculatedAt: DateTime.utc(2026, 12, 1, 8, 0),
          material: 10000,
          labor: 900,
          overhead: 300,
          suggestedPrice: 25000,
        ),
        // Latest FX-01 revision in Dec
        _rec(
          id: 'calc-2',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: dec,
          calculatedAt: DateTime.utc(2026, 12, 2, 10, 0),
          material: 11115,
          labor: 950,
          overhead: 340,
          suggestedPrice: 28000,
        ),
        // Another menu in Dec
        _rec(
          id: 'calc-3',
          productId: 'p-latte',
          productName: 'Cafe Latte',
          period: dec,
          calculatedAt: DateTime.utc(2026, 12, 2, 11, 0),
          material: 18463,
          labor: 1400,
          overhead: 490,
          suggestedPrice: 45500,
        ),
        // Different period (excluded from Dec composition)
        _rec(
          id: 'calc-0',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: nov,
          calculatedAt: DateTime.utc(2026, 11, 15, 9, 0),
          material: 10500,
          labor: 950,
          overhead: 340,
          suggestedPrice: 26500,
        ),
      ];

      final composition = ReportAggregator.buildCostComposition(
        records: records,
        period: dec,
      );

      expect(composition.length, 2);
      // Sorted alphabetically: Cafe Latte, then Es Kopi Gula Aren
      expect(composition[0].productName, 'Cafe Latte');
      expect(composition[0].recordId, 'calc-3');
      expect(composition[0].revisionCount, 1);

      final aren = composition[1];
      expect(aren.productName, 'Es Kopi Gula Aren');
      expect(aren.recordId, 'calc-2');
      expect(aren.revisionCount, 2);
      expect(aren.unitCost, Decimal.fromInt(12405));
      // Shares sum to ~100% (within 0.01% rounding across 4 decimal digits)
      final shareSum = aren.materialPct + aren.laborPct + aren.overheadPct;
      expect((shareSum - Decimal.fromInt(100)).abs() <= Decimal.parse('0.01'), isTrue);
    });

    test('buildMonthlyTrends orders months chronologically, computes latest delta, and handles single-period safely', () {
      final records = [
        _rec(
          id: 'c-dec',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: DateTime(2026, 12, 1),
          calculatedAt: DateTime.utc(2026, 12, 2, 10, 0),
          material: 11115,
          labor: 950,
          overhead: 340,
          suggestedPrice: 28000,
        ),
        _rec(
          id: 'c-oct',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: DateTime(2026, 10, 1),
          calculatedAt: DateTime.utc(2026, 10, 10, 10, 0),
          material: 10000,
          labor: 950,
          overhead: 340,
          suggestedPrice: 25500,
        ),
        _rec(
          id: 'c-nov',
          productId: 'p-aren',
          productName: 'Es Kopi Gula Aren',
          period: DateTime(2026, 11, 1),
          calculatedAt: DateTime.utc(2026, 11, 12, 10, 0),
          material: 10615,
          labor: 950,
          overhead: 340,
          suggestedPrice: 26500,
        ),
        // Single-period menu
        _rec(
          id: 'c-latte',
          productId: 'p-latte',
          productName: 'Cafe Latte',
          period: DateTime(2026, 12, 1),
          calculatedAt: DateTime.utc(2026, 12, 2, 11, 0),
          material: 18463,
          labor: 1400,
          overhead: 490,
          suggestedPrice: 45500,
        ),
      ];

      final trends = ReportAggregator.buildMonthlyTrends(records);
      expect(trends.length, 2);

      final latte = trends[0];
      expect(latte.productName, 'Cafe Latte');
      expect(latte.hasMultiPeriodTrend, isFalse);
      expect(latte.points.length, 1);
      expect(latte.latestDelta, isNull);

      final aren = trends[1];
      expect(aren.productName, 'Es Kopi Gula Aren');
      expect(aren.hasMultiPeriodTrend, isTrue);
      expect(aren.points.map((p) => p.period.month).toList(), [10, 11, 12]);
      expect(aren.latestDelta, isNotNull);
      expect(aren.latestDelta!.deltaRupiah, Decimal.fromInt(500));
    });

    test('returns empty collections when no history exists', () {
      expect(
        ReportAggregator.buildCostComposition(
          records: const [],
          period: DateTime(2026, 12, 1),
        ),
        isEmpty,
      );
      expect(ReportAggregator.buildMonthlyTrends(const []), isEmpty);
    });
  });
}
