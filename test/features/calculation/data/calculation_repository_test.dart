import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fx01_hpp_json.dart';

void main() {
  group('SupabaseCalculationRepository.mapResultJson (display-only mapping)', () {
    test('maps FX-01 Es Kopi Gula Aren: Rp12.405 = bahan 11.115 + tenaga kerja 950 + overhead 340', () {
      final result = SupabaseCalculationRepository.mapResultJson(fx01EsKopiJson());

      expect(result.isDisplayOnly, isTrue);
      expect(result.productName, 'Es Kopi Gula Aren');
      expect(result.capacityMode, CapacityMode.capacity);
      expect(result.materialCost, Decimal.parse('11115'));
      expect(result.laborCost, Decimal.parse('950'));
      expect(result.overheadCost, Decimal.parse('340'));
      expect(result.batchCost, Decimal.parse('12405'));
      expect(result.unitCost, Decimal.parse('12405'));
      expect(result.ingredients, hasLength(5));
      expect(result.laborLines.map((l) => l.activity),
          ['Persiapan bahan', 'Pembuatan minuman']);
      expect(result.overheadLines.map((l) => l.activity),
          ['Mesin kopi', 'Pengemasan']);
      expect(result.warnings, isEmpty);
    });

    test('maps FX-01 Cafe Latte with 5% waste and keeps server warning text verbatim', () {
      final result = SupabaseCalculationRepository.mapResultJson(fx01LatteJson());

      final syrup = result.ingredients.firstWhere((i) => i.ingredient == 'Sirup karamel');
      expect(syrup.wastePct, Decimal.parse('0.05'));
      // display-only: the double round trip may shift the last digit (see jsonb_precision_test)
      expect(
        (result.unitCost - Decimal.parse('20353.157894736842')).abs() <
            Decimal.parse('0.000000001'),
        isTrue,
      );
      expect(result.warnings, ['Pemakaian driver melebihi kapasitas pada: Mesin kopi']);
    });

    test('parses absorb_all mode', () {
      final json = fx01EsKopiJson()..['capacity_mode'] = 'absorb_all';
      expect(
        SupabaseCalculationRepository.mapResultJson(json).capacityMode,
        CapacityMode.absorbAll,
      );
    });

    test('rejects a non-object response and unreadable numbers with a clear failure', () {
      expect(
        () => SupabaseCalculationRepository.mapResultJson('oops'),
        throwsA(isA<DatabaseFailure>()),
      );
      final broken = fx01EsKopiJson()..['unit_cost'] = null;
      expect(
        () => SupabaseCalculationRepository.mapResultJson(broken),
        throwsA(isA<DatabaseFailure>()),
      );
    });
  });

  group('classifyHppFailure (server fail-loudly messages, docs/02 §5)', () {
    test('routes each documented message to the screen that fixes it', () {
      expect(
        classifyHppFailure('Resep minimal 1 bahan baku', CapacityMode.capacity),
        HppFailureAction.completeRecipe,
      );
      expect(
        classifyHppFailure(
          'Ada biaya sumber daya periode 2026-04-01 yang belum dialokasikan ke aktivitas',
          CapacityMode.capacity,
        ),
        HppFailureAction.allocateCosts,
      );
      const driverMsg =
          'Kapasitas atau volume driver belum diisi untuk aktivitas: Mesin kopi (periode 2026-04-01)';
      expect(classifyHppFailure(driverMsg, CapacityMode.capacity),
          HppFailureAction.fillCapacity);
      expect(classifyHppFailure(driverMsg, CapacityMode.absorbAll),
          HppFailureAction.fillVolume);
      expect(
        classifyHppFailure('Produk tidak ditemukan atau tidak ada akses', CapacityMode.capacity),
        HppFailureAction.none,
      );
    });
  });
}
