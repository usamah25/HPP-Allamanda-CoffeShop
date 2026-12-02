import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fx01_hpp_json.dart';

Map<String, dynamic> _fx01CalculationRow({
  String id = 'calc-1',
  String calculatedAt = '2026-12-02T08:00:00Z',
}) {
  final snapshot = Map<String, dynamic>.from(fx01EsKopiJson());
  snapshot['pricing'] = <String, dynamic>{
    'method': 'margin',
    'percent': 55.0,
    'raw_price': 27566.666667,
    'rounding_step': 500,
    'suggested_price': 28000.0,
    'profit_per_unit': 15595.0,
  };
  return <String, dynamic>{
    'id': id,
    'workspace_id': 'ws-1',
    'product_id': 'prod-aren',
    'product_name': 'Es Kopi Gula Aren',
    'period': '2026-12-01',
    'calculated_at': calculatedAt,
    'created_by': 'u-1',
    'yield_qty': 1.0,
    'material_cost': 11115.0,
    'labor_cost': 950.0,
    'overhead_cost': 340.0,
    'total_cost': 12405.0,
    'unit_cost': 12405.0,
    'capacity_mode': 'capacity',
    'pricing_method': 'margin',
    'pricing_percent': 55.0,
    'suggested_price': 28000.0,
    'formula_version': 1,
    'snapshot': snapshot,
  };
}

void main() {
  group('SupabaseCalculationHistoryRepository.mapRow (US-602)', () {
    test('parses immutable calculations row and nested FX-01 snapshot cleanly as display-only Decimal', () {
      final record = SupabaseCalculationHistoryRepository.mapRow(
        _fx01CalculationRow(),
      );

      expect(record.isDisplayOnly, isTrue);
      expect(record.id, 'calc-1');
      expect(record.productName, 'Es Kopi Gula Aren');
      expect(record.period, DateTime(2026, 12, 1));
      expect(record.materialCost, Decimal.fromInt(11115));
      expect(record.laborCost, Decimal.fromInt(950));
      expect(record.overheadCost, Decimal.fromInt(340));
      expect(record.totalCost, Decimal.fromInt(12405));
      expect(record.unitCost, Decimal.fromInt(12405));
      expect(record.capacityMode, CapacityMode.capacity);
      expect(record.pricingMethod, PricingMethod.margin);
      expect(record.pricingPercent, Decimal.fromInt(55));
      expect(record.suggestedPrice, Decimal.fromInt(28000));
      expect(record.profitPerUnit, Decimal.fromInt(15595));
      expect(record.roundingStep, 500);
      expect(record.formulaVersion, 1);
      expect(record.ingredients.length, 5);
      expect(record.laborLines.length, 2);
      expect(record.overheadLines.length, 2);
      expect(record.warnings, isEmpty);
    });

    test('supports nullable product_id when original product was removed while keeping snapshot intact', () {
      final row = _fx01CalculationRow()..['product_id'] = null;
      final record = SupabaseCalculationHistoryRepository.mapRow(row);
      expect(record.productId, isNull);
      expect(record.productName, 'Es Kopi Gula Aren');
      expect(record.productGroupKey, 'name:Es Kopi Gula Aren');
    });

    test('computeRevisionInfo assigns chronological 1-based revision numbers per product and period (P6-06)', () {
      final r1 = SupabaseCalculationHistoryRepository.mapRow(
        _fx01CalculationRow(
          id: 'calc-1',
          calculatedAt: '2026-12-01T08:00:00Z',
        ),
      );
      final r2 = SupabaseCalculationHistoryRepository.mapRow(
        _fx01CalculationRow(
          id: 'calc-2',
          calculatedAt: '2026-12-02T09:00:00Z',
        ),
      );
      final rOtherPeriod = SupabaseCalculationHistoryRepository.mapRow(
        _fx01CalculationRow(
          id: 'calc-3',
          calculatedAt: '2027-01-05T10:00:00Z',
        )..['period'] = '2027-01-01',
      );

      final map = computeRevisionInfo([r2, r1, rOtherPeriod]);
      expect(map['calc-1']?.revisionNumber, 1);
      expect(map['calc-1']?.totalRevisions, 2);
      expect(map['calc-1']?.hasMultipleRevisions, isTrue);
      expect(map['calc-2']?.revisionNumber, 2);
      expect(map['calc-2']?.totalRevisions, 2);
      expect(map['calc-3']?.revisionNumber, 1);
      expect(map['calc-3']?.hasMultipleRevisions, isFalse);
    });

    test('matchesOutcome accurately detects identical vs changed outcome (P6-06)', () {
      final r = SupabaseCalculationHistoryRepository.mapRow(
        _fx01CalculationRow(),
      );
      expect(
        r.matchesOutcome(
          unitCost: Decimal.fromInt(12405),
          method: PricingMethod.margin,
          percent: Decimal.fromInt(55),
          suggestedPrice: Decimal.fromInt(28000),
        ),
        isTrue,
      );
      expect(
        r.matchesOutcome(
          unitCost: Decimal.fromInt(12405),
          method: PricingMethod.margin,
          percent: Decimal.fromInt(50),
          suggestedPrice: Decimal.fromInt(25000),
        ),
        isFalse,
      );
    });
  });
}
