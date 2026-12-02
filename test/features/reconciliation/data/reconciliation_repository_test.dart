import 'dart:convert';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fx01ReconciliationCapacityJson() => jsonDecode('''
{
  "period": "2026-04-01",
  "resource_total": 10000000.000000000000,
  "allocated_total": 10000000.000000000000,
  "unallocated_total": 0.000000000000,
  "absorbed_total": 8800000.000000000000,
  "unused_total": 1200000.000000000000,
  "activities": [
    {
      "activity_id": "act-prep",
      "activity_name": "Persiapan bahan",
      "cost_class": "labor",
      "driver_name": "menit",
      "pool": 1650000.000000000000,
      "capacity_qty": 16500,
      "consumed_qty": 12500,
      "rate": 100.000000000000,
      "absorbed": 1250000.000000000000,
      "unused": 400000.000000000000
    },
    {
      "activity_id": "act-machine",
      "activity_name": "Mesin kopi",
      "cost_class": "overhead",
      "driver_name": "shot espresso",
      "pool": 2400000.000000000000,
      "capacity_qty": 8000,
      "consumed_qty": 7500,
      "rate": 300.000000000000,
      "absorbed": 2250000.000000000000,
      "unused": 150000.000000000000
    },
    {
      "activity_id": "act-brew",
      "activity_name": "Pembuatan minuman",
      "cost_class": "labor",
      "driver_name": "menit",
      "pool": 5600000.000000000000,
      "capacity_qty": 22400,
      "consumed_qty": 20000,
      "rate": 250.000000000000,
      "absorbed": 5000000.000000000000,
      "unused": 600000.000000000000
    },
    {
      "activity_id": "act-pack",
      "activity_name": "Pengemasan",
      "cost_class": "overhead",
      "driver_name": "unit",
      "pool": 350000.000000000000,
      "capacity_qty": 8750,
      "consumed_qty": 7500,
      "rate": 40.000000000000,
      "absorbed": 300000.000000000000,
      "unused": 50000.000000000000
    }
  ]
}
''') as Map<String, dynamic>;

void main() {
  group('SupabaseReconciliationRepository.mapReconciliationJson (US-503)', () {
    test('maps FX-01 capacity mode accurately and verifies both conservation identities', () {
      final recon = SupabaseReconciliationRepository.mapReconciliationJson(
        _fx01ReconciliationCapacityJson(),
      );

      expect(recon.isDisplayOnly, isTrue);
      expect(recon.resourceTotal, Decimal.parse('10000000'));
      expect(recon.allocatedTotal, Decimal.parse('10000000'));
      expect(recon.unallocatedTotal, Decimal.zero);
      expect(recon.absorbedTotal, Decimal.parse('8800000'));
      expect(recon.unusedTotal, Decimal.parse('1200000'));
      expect(recon.unusedPercentOfPool, Decimal.parse('12'));
      expect(recon.isUnusedHigh, isFalse);
      expect(recon.resourceIdentityHolds, isTrue);
      expect(recon.poolIdentityHolds, isTrue);
      expect(recon.isFullyReconciled, isTrue);
      expect(recon.activities, hasLength(4));

      final machine = recon.activities[1];
      expect(machine.activityName, 'Mesin kopi');
      expect(machine.utilizationPercent, Decimal.parse('93.75'));
      expect(machine.isUnderUtilized, isFalse);
      expect(machine.isOverUtilized, isFalse);
      expect(machine.isRateMissing, isFalse);
    });

    test('supports partial allocation: resource = allocated + unallocated holds while hasUnallocated = true', () {
      final json = jsonDecode('''
      {
        "period": "2026-04-01",
        "resource_total": 10000000,
        "allocated_total": 8500000,
        "unallocated_total": 1500000,
        "absorbed_total": 6000000,
        "unused_total": 2500000,
        "activities": []
      }
      ''');

      final recon = SupabaseReconciliationRepository.mapReconciliationJson(json);

      // Universal identities BOTH hold even when unallocated_total > 0 (D-21 / Plan §1)
      expect(recon.resourceIdentityHolds, isTrue);
      expect(recon.poolIdentityHolds, isTrue);
      expect(recon.identitiesHold, isTrue);
      expect(recon.hasUnallocated, isTrue);
      expect(recon.isFullyReconciled, isFalse);
      // 2,500,000 / 8,500,000 = 29.41% > 20%
      expect(recon.isUnusedHigh, isTrue);
    });

    test('flags under-utilization (< 60%), over-utilization (> 100%), and missing rate cleanly', () {
      final json = jsonDecode('''
      {
        "period": "2026-04-01",
        "resource_total": 3000000,
        "allocated_total": 3000000,
        "unallocated_total": 0,
        "absorbed_total": 1600000,
        "unused_total": 1400000,
        "activities": [
          {
            "activity_id": "a1",
            "activity_name": "Low Util",
            "cost_class": "labor",
            "driver_name": "menit",
            "pool": 1000000,
            "capacity_qty": 1000,
            "consumed_qty": 500,
            "rate": 1000,
            "absorbed": 500000,
            "unused": 500000
          },
          {
            "activity_id": "a2",
            "activity_name": "Over Util",
            "cost_class": "overhead",
            "driver_name": "shot",
            "pool": 1000000,
            "capacity_qty": 1000,
            "consumed_qty": 1100,
            "rate": 1000,
            "absorbed": 1100000,
            "unused": -100000
          },
          {
            "activity_id": "a3",
            "activity_name": "No Cap",
            "cost_class": "overhead",
            "driver_name": "unit",
            "pool": 1000000,
            "capacity_qty": null,
            "consumed_qty": 0,
            "rate": null,
            "absorbed": 0,
            "unused": 1000000
          }
        ]
      }
      ''');

      final recon = SupabaseReconciliationRepository.mapReconciliationJson(json);
      expect(recon.activities[0].isUnderUtilized, isTrue);
      expect(recon.activities[1].isOverUtilized, isTrue);
      expect(recon.activities[2].isRateMissing, isTrue);
      expect(recon.activities[2].utilizationPercent, isNull);
    });

    test('rejects non-map response with explicit DatabaseFailure', () {
      expect(
        () => SupabaseReconciliationRepository.mapReconciliationJson('invalid'),
        throwsA(isA<DatabaseFailure>()),
      );
    });
  });
}
