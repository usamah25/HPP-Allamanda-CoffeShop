import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/recipes/data/recipe_repository.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SupabaseRecipeRepository.buildUpsertPayload', () {
    test('converts kg/L quantities to canonical base units as exact Decimal strings', () {
      final payload = SupabaseRecipeRepository.buildUpsertPayload(
        workspaceId: 'ws-1',
        input: RecipeItemInput(
          productId: 'prod-1',
          ingredientId: 'ing-1',
          qtyInput: Decimal.parse('0.5'),
          inputUnit: InputUnit.kg,
        ),
        expectedBaseUnit: BaseUnit.g,
      );

      expect(payload['workspace_id'], 'ws-1');
      expect(payload['product_id'], 'prod-1');
      expect(payload['ingredient_id'], 'ing-1');
      expect(payload['qty_base'], '500');
    });

    test('rejects non-positive quantities and incompatible unit families', () {
      expect(
        () => SupabaseRecipeRepository.buildUpsertPayload(
          workspaceId: 'ws-1',
          input: RecipeItemInput(
            productId: 'prod-1',
            ingredientId: 'ing-1',
            qtyInput: Decimal.zero,
            inputUnit: InputUnit.g,
          ),
          expectedBaseUnit: BaseUnit.g,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseRecipeRepository.buildUpsertPayload(
          workspaceId: 'ws-1',
          input: RecipeItemInput(
            productId: 'prod-1',
            ingredientId: 'ing-1',
            qtyInput: Decimal.parse('50'),
            inputUnit: InputUnit.ml,
          ),
          expectedBaseUnit: BaseUnit.g,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseRecipeRepository.mapBreakdownJson', () {
    test('parses all server TEXT numeric fields into exact Decimal values (including 5% waste Cafe Latte)', () {
      final breakdown = SupabaseRecipeRepository.mapBreakdownJson({
        'is_preview': true,
        'product_id': 'prod-latte',
        'product_name': 'Cafe Latte',
        'yield_qty': '1',
        'yield_label': 'gelas',
        'material_total': '19063.157894736842',
        'material_per_unit': '19063.157894736842',
        'items': [
          {
            'id': 'ri-1',
            'ingredient_id': 'ing-syrup',
            'ingredient_name': 'Sirup karamel',
            'qty_base': '10',
            'base_unit': 'ml',
            'waste_pct': '0.05',
            'unit_cost': '120',
            'line_cost': '1263.157894736842',
            'is_estimate': true,
            'is_archived': false,
          },
        ],
      });

      expect(breakdown.isPreview, isTrue);
      expect(breakdown.materialTotal, Decimal.parse('19063.157894736842'));
      expect(breakdown.materialPerUnit, Decimal.parse('19063.157894736842'));
      expect(breakdown.items.single.lineCost, Decimal.parse('1263.157894736842'));
      expect(breakdown.items.single.wastePct, Decimal.parse('0.05'));
    });

    test('rejects raw double/num JSON fields instead of exact TEXT strings', () {
      expect(
        () => SupabaseRecipeRepository.mapBreakdownJson({
          'is_preview': true,
          'product_id': 'prod-1',
          'product_name': 'Test',
          'yield_qty': 1, // must be string
          'yield_label': 'gelas',
          'material_total': '100',
          'material_per_unit': '100',
          'items': const [],
        }),
        throwsA(isA<DatabaseFailure>()),
      );
    });
  });
}
