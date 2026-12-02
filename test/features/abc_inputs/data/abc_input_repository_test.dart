import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/abc_inputs/data/abc_input_repository.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final period = DateTime.utc(2026, 4, 1);

  group('SupabaseAbcInputRepository.buildCapacityPayload (US-404a)', () {
    test('serializes capacity_qty as exact Decimal string and requires D-19 source_note', () {
      final payload = SupabaseAbcInputRepository.buildCapacityPayload(
        workspaceId: 'ws-1',
        period: period,
        input: ActivityCapacityInput(
          activityId: 'act-1',
          capacityQty: Decimal.parse('4000.5'),
          isEstimate: true,
          sourceNote: '  Perkiraan awal  ',
        ),
      );

      expect(payload, {
        'workspace_id': 'ws-1',
        'activity_id': 'act-1',
        'period': '2026-04-01',
        'capacity_qty': '4000.5',
        'is_estimate': true,
        'source_note': 'Perkiraan awal',
      });
      expect(payload['capacity_qty'], isA<String>());
    });

    test('rejects capacity_qty <= 0 and empty source_note for both Estimasi and Aktual', () {
      expect(
        () => SupabaseAbcInputRepository.buildCapacityPayload(
          workspaceId: 'ws-1',
          period: period,
          input: ActivityCapacityInput(
            activityId: 'act-1',
            capacityQty: Decimal.zero,
            isEstimate: true,
            sourceNote: 'Perkiraan awal',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseAbcInputRepository.buildCapacityPayload(
          workspaceId: 'ws-1',
          period: period,
          input: ActivityCapacityInput(
            activityId: 'act-1',
            capacityQty: Decimal.parse('1000'),
            isEstimate: true,
            sourceNote: '   ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseAbcInputRepository.buildCapacityPayload(
          workspaceId: 'ws-1',
          period: period,
          input: ActivityCapacityInput(
            activityId: 'act-1',
            capacityQty: Decimal.parse('1000'),
            isEstimate: false,
            sourceNote: '',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseAbcInputRepository.buildUsagePayload (US-404b)', () {
    test('allows zero and fractional Decimal driver_qty_per_batch as exact strings', () {
      final zeroPayload = SupabaseAbcInputRepository.buildUsagePayload(
        workspaceId: 'ws-1',
        input: ProductActivityUsageInput(
          productId: 'prod-matcha',
          activityId: 'act-espresso',
          driverQtyPerBatch: Decimal.zero,
          isEstimate: false,
          sourceNote: 'Wawancara karyawan',
        ),
      );
      expect(zeroPayload['driver_qty_per_batch'], '0');
      expect(zeroPayload['is_estimate'], isFalse);

      final fracPayload = SupabaseAbcInputRepository.buildUsagePayload(
        workspaceId: 'ws-1',
        input: ProductActivityUsageInput(
          productId: 'prod-aren',
          activityId: 'act-brew',
          driverQtyPerBatch: Decimal.parse('2.5'),
          isEstimate: true,
          sourceNote: 'Stopwatch',
        ),
      );
      expect(fracPayload['driver_qty_per_batch'], '2.5');
      expect(fracPayload['driver_qty_per_batch'], isA<String>());
    });

    test('rejects negative driver_qty_per_batch and empty source_note', () {
      expect(
        () => SupabaseAbcInputRepository.buildUsagePayload(
          workspaceId: 'ws-1',
          input: ProductActivityUsageInput(
            productId: 'prod-1',
            activityId: 'act-1',
            driverQtyPerBatch: Decimal.parse('-0.1'),
            isEstimate: true,
            sourceNote: 'Stopwatch',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseAbcInputRepository.buildUsagePayload(
          workspaceId: 'ws-1',
          input: ProductActivityUsageInput(
            productId: 'prod-1',
            activityId: 'act-1',
            driverQtyPerBatch: Decimal.parse('1'),
            isEstimate: true,
            sourceNote: '',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseAbcInputRepository.buildVolumePayload (US-405)', () {
    test('allows zero and positive units_produced as exact strings and requires source_note', () {
      final payload = SupabaseAbcInputRepository.buildVolumePayload(
        workspaceId: 'ws-1',
        period: period,
        input: ProductionVolumeInput(
          productId: 'prod-1',
          unitsProduced: Decimal.parse('1200'),
          isEstimate: true,
          sourceNote: 'Perkiraan awal',
        ),
      );

      expect(payload, {
        'workspace_id': 'ws-1',
        'product_id': 'prod-1',
        'period': '2026-04-01',
        'units_produced': '1200',
        'is_estimate': true,
        'source_note': 'Perkiraan awal',
      });
      expect(payload['units_produced'], isA<String>());

      final zeroPayload = SupabaseAbcInputRepository.buildVolumePayload(
        workspaceId: 'ws-1',
        period: period,
        input: ProductionVolumeInput(
          productId: 'prod-1',
          unitsProduced: Decimal.zero,
          isEstimate: false,
          sourceNote: 'Nota',
        ),
      );
      expect(zeroPayload['units_produced'], '0');
    });

    test('rejects negative units_produced and blank source_note', () {
      expect(
        () => SupabaseAbcInputRepository.buildVolumePayload(
          workspaceId: 'ws-1',
          period: period,
          input: ProductionVolumeInput(
            productId: 'prod-1',
            unitsProduced: Decimal.parse('-5'),
            isEstimate: true,
            sourceNote: 'Perkiraan awal',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseAbcInputRepository.buildVolumePayload(
          workspaceId: 'ws-1',
          period: period,
          input: ProductionVolumeInput(
            productId: 'prod-1',
            unitsProduced: Decimal.parse('100'),
            isEstimate: true,
            sourceNote: ' ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
