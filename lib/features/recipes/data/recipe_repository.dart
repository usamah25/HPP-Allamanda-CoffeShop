import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for recipe items & server-side material preview (US-401).
abstract interface class RecipeRepository {
  Future<RecipeMaterialBreakdown> getMaterialBreakdown({
    required String productId,
  });

  Future<void> upsertRecipeItem({
    required String workspaceId,
    required RecipeItemInput input,
    required BaseUnit expectedBaseUnit,
  });

  Future<void> deleteRecipeItem({required String recipeItemId});
}

class SupabaseRecipeRepository implements RecipeRepository {
  const SupabaseRecipeRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<RecipeMaterialBreakdown> getMaterialBreakdown({
    required String productId,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'recipe_material_breakdown',
        params: {'p_product': productId},
      );
      return mapBreakdownJson(Map<String, dynamic>.from(raw as Map));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> upsertRecipeItem({
    required String workspaceId,
    required RecipeItemInput input,
    required BaseUnit expectedBaseUnit,
  }) async {
    final payload = buildUpsertPayload(
      workspaceId: workspaceId,
      input: input,
      expectedBaseUnit: expectedBaseUnit,
    );
    try {
      await _client
          .from('recipe_items')
          .upsert(payload, onConflict: 'product_id,ingredient_id');
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteRecipeItem({required String recipeItemId}) async {
    try {
      await _client.from('recipe_items').delete().eq('id', recipeItemId);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  /// Validates and converts [RecipeItemInput] to canonical `qty_base` string (`Decimal`, no `double`).
  @visibleForTesting
  static Map<String, dynamic> buildUpsertPayload({
    required String workspaceId,
    required RecipeItemInput input,
    required BaseUnit expectedBaseUnit,
  }) {
    if (input.qtyInput <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Takaran bahan harus lebih besar dari nol.',
        actionHint: 'Masukkan takaran positif (boleh angka pecahan, mis. 18 atau 0,5).',
      );
    }

    final conversion = UnitConverter.toBaseUnit(
      quantity: input.qtyInput,
      fromUnit: input.inputUnit,
    );
    if (conversion.baseUnit != expectedBaseUnit) {
      throw ValidationFailure(
        message:
            'Satuan takaran (${input.inputUnit.symbol}) tidak cocok dengan satuan dasar bahan (${expectedBaseUnit.dbValue}).',
        actionHint: 'Pilih satuan yang sejenis dengan satuan dasar bahan baku.',
      );
    }

    return <String, dynamic>{
      'workspace_id': workspaceId,
      'product_id': input.productId,
      'ingredient_id': input.ingredientId,
      'qty_base': conversion.quantityBase.toString(),
    };
  }

  /// Strictly parses server JSON strings into exact [Decimal] values (never `double`).
  @visibleForTesting
  static RecipeMaterialBreakdown mapBreakdownJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>? ?? const <dynamic>[]);
    final items = rawItems.map((entry) {
      final row = Map<String, dynamic>.from(entry as Map);
      return RecipeLineCost(
        id: row['id'] as String,
        ingredientId: row['ingredient_id'] as String,
        ingredientName: row['ingredient_name'] as String,
        qtyBase: _parseExactDecimalString(row['qty_base'], 'qty_base'),
        baseUnit: BaseUnit.fromDbValue(row['base_unit'] as String),
        wastePct: _parseExactDecimalString(row['waste_pct'], 'waste_pct'),
        unitCost: _parseExactDecimalString(row['unit_cost'], 'unit_cost'),
        lineCost: _parseExactDecimalString(row['line_cost'], 'line_cost'),
        isEstimate: (row['is_estimate'] as bool?) ?? true,
        isArchived: (row['is_archived'] as bool?) ?? false,
      );
    }).toList(growable: false);

    return RecipeMaterialBreakdown(
      isPreview: (json['is_preview'] as bool?) ?? true,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      yieldQty: _parseExactDecimalString(json['yield_qty'], 'yield_qty'),
      yieldLabel: (json['yield_label'] as String?) ?? 'gelas',
      items: items,
      materialTotal:
          _parseExactDecimalString(json['material_total'], 'material_total'),
      materialPerUnit: _parseExactDecimalString(
        json['material_per_unit'],
        'material_per_unit',
      ),
    );
  }

  static Decimal _parseExactDecimalString(Object? value, String fieldName) {
    if (value is! String || value.trim().isEmpty) {
      throw DatabaseFailure(
        message: 'Format angka dari server tidak valid ($fieldName).',
        actionHint: 'Pastikan migrasi database terbaru sudah terpasang.',
      );
    }
    return Decimal.parse(value.trim());
  }
}
