import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

void main() {
  late _MockSupabaseClient mockClient;
  late SupabaseIngredientRepository repository;

  setUp(() {
    mockClient = _MockSupabaseClient();
    repository = SupabaseIngredientRepository(mockClient);
  });

  group('SupabaseIngredientRepository.buildWritePayload', () {
    test('converts kg/L to canonical base units as exact numeric strings', () {
      final payload = SupabaseIngredientRepository.buildWritePayload(
        IngredientInput(
          name: '  Kopi Arabika  ',
          categoryId: 'cat-1',
          purchasePrice: Decimal.parse('300000'),
          purchaseQtyInput: Decimal.parse('1'),
          purchaseUnit: InputUnit.kg,
          purchasedAt: DateTime(2026, 11, 29),
          wastePct: Decimal.parse('0.05'),
          isEstimate: false,
          sourceNote: '  Nota Toko Kopi 29/11  ',
        ),
      );

      expect(payload['name'], 'Kopi Arabika');
      expect(payload['category_id'], 'cat-1');
      expect(payload['base_unit'], 'g');
      expect(payload['purchase_price'], '300000');
      expect(payload['purchase_qty_base'], '1000');
      expect(payload['purchase_qty_input'], '1');
      expect(payload['purchase_unit_input'], 'kg');
      expect(payload['purchased_at'], '2026-11-29');
      expect(payload['waste_pct'], '0.05');
      expect(payload['is_estimate'], false);
      expect(payload['source_note'], 'Nota Toko Kopi 29/11');
    });

    test('rejects blank name, negative price, invalid waste, and actual without proof', () {
      expect(
        () => SupabaseIngredientRepository.buildWritePayload(
          IngredientInput(
            name: '   ',
            purchasePrice: Decimal.parse('1000'),
            purchaseQtyInput: Decimal.one,
            purchaseUnit: InputUnit.kg,
            wastePct: Decimal.zero,
            isEstimate: true,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseIngredientRepository.buildWritePayload(
          IngredientInput(
            name: 'Susu',
            purchasePrice: Decimal.parse('-1'),
            purchaseQtyInput: Decimal.one,
            purchaseUnit: InputUnit.l,
            wastePct: Decimal.zero,
            isEstimate: true,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseIngredientRepository.buildWritePayload(
          IngredientInput(
            name: 'Sirup',
            purchasePrice: Decimal.parse('90000'),
            purchaseQtyInput: Decimal.parse('750'),
            purchaseUnit: InputUnit.ml,
            wastePct: Decimal.one, // must be < 1
            isEstimate: true,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseIngredientRepository.buildWritePayload(
          IngredientInput(
            name: 'Kopi',
            purchasePrice: Decimal.parse('300000'),
            purchaseQtyInput: Decimal.one,
            purchaseUnit: InputUnit.kg,
            wastePct: Decimal.zero,
            isEstimate: false,
            sourceNote: '   ',
          ),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            contains('Aktual'),
          ),
        ),
      );

      // D-19: Estimasi inputs also require non-blank source_note at UI & repository layers
      expect(
        () => SupabaseIngredientRepository.buildWritePayload(
          IngredientInput(
            name: 'Kopi',
            purchasePrice: Decimal.parse('300000'),
            purchaseQtyInput: Decimal.one,
            purchaseUnit: InputUnit.kg,
            wastePct: Decimal.zero,
            isEstimate: true,
            sourceNote: '   ',
          ),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            contains('Catatan sumber wajib diisi'),
          ),
        ),
      );
    });
  });

  group('SupabaseIngredientRepository row mapping & validation', () {
    test('rejects blank category name before calling Supabase', () async {
      await expectLater(
        repository.createCategory(workspaceId: 'ws-1', name: '   '),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repository.updateCategory(id: 'cat-1', name: ''),
        throwsA(isA<ValidationFailure>()),
      );
      verifyNever(() => mockClient.from(any()));
    });

    test('maps ingredient and price history rows with exact Decimal unit cost', () {
      final ing = SupabaseIngredientRepository.mapIngredientRow({
        'id': 'ing-1',
        'workspace_id': 'ws-1',
        'category_id': 'cat-1',
        'name': 'Kopi',
        'base_unit': 'g',
        'purchase_price': 300000,
        'purchase_qty_base': 1000,
        'purchase_qty_input': 1,
        'purchase_unit_input': 'kg',
        'purchased_at': '2026-11-01',
        'waste_pct': '0.05',
        'is_archived': false,
        'is_estimate': false,
        'source_note': 'Nota 01/11',
        'created_at': '2026-11-01T00:00:00Z',
        'ingredient_categories': {'name': 'Biji Kopi'},
      });

      expect(ing.categoryName, 'Biji Kopi');
      expect(ing.unitCostPerBase, Decimal.parse('300'));
      expect(ing.effectiveInputUnit, InputUnit.kg);
      expect(ing.isEstimate, isFalse);

      final entry = SupabaseIngredientRepository.mapPriceHistoryRow({
        'id': 'ph-1',
        'workspace_id': 'ws-1',
        'ingredient_id': 'ing-1',
        'purchase_price': '80000',
        'purchase_qty_base': '1000',
        'purchased_at': '2026-11-01',
        'is_estimate': false,
        'source_note': 'Nota Susu',
        'created_at': '2026-11-01T00:00:00Z',
      });

      expect(entry.unitCostPerBase, Decimal.parse('80'));
      expect(entry.isEstimate, isFalse);
      expect(entry.sourceNote, 'Nota Susu');
    });
  });
}
