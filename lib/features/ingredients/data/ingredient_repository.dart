import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction hiding Supabase access for US-301 & US-302.
abstract interface class IngredientRepository {
  Future<List<IngredientCategory>> listCategories({
    required String workspaceId,
  });

  Future<IngredientCategory> createCategory({
    required String workspaceId,
    required String name,
  });

  Future<IngredientCategory> updateCategory({
    required String id,
    required String name,
  });

  Future<void> deleteCategory({required String id});

  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  });

  Future<Ingredient> getIngredient({required String id});

  Future<Ingredient> createIngredient({
    required String workspaceId,
    required IngredientInput input,
  });

  Future<Ingredient> updateIngredient({
    required String id,
    required IngredientInput input,
  });

  Future<Ingredient> setArchived({
    required String id,
    required bool isArchived,
  });

  Future<void> deleteIngredient({required String id});

  Future<bool> isUsedInRecipes({required String ingredientId});

  Future<List<IngredientPriceEntry>> listPriceHistory({
    required String ingredientId,
  });
}

class SupabaseIngredientRepository implements IngredientRepository {
  const SupabaseIngredientRepository(this._client);

  final SupabaseClient _client;

  static const _ingredientSelect =
      'id, workspace_id, category_id, name, base_unit, purchase_price, '
      'purchase_qty_base, purchase_qty_input, purchase_unit_input, purchased_at, '
      'waste_pct, is_archived, is_estimate, source_note, created_at, '
      'ingredient_categories(name)';

  static const _priceHistorySelect =
      'id, workspace_id, ingredient_id, purchase_price, purchase_qty_base, '
      'purchased_at, is_estimate, source_note, created_at';

  @override
  Future<List<IngredientCategory>> listCategories({
    required String workspaceId,
  }) async {
    try {
      final rows = await _client
          .from('ingredient_categories')
          .select('id, workspace_id, name')
          .eq('workspace_id', workspaceId)
          .order('name', ascending: true);

      return rows.map(mapCategoryRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<IngredientCategory> createCategory({
    required String workspaceId,
    required String name,
  }) async {
    final trimmed = _validateName(name, 'Nama kategori wajib diisi.');
    try {
      final row = await _client
          .from('ingredient_categories')
          .insert({
            'workspace_id': workspaceId,
            'name': trimmed,
          })
          .select('id, workspace_id, name')
          .single();

      return mapCategoryRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<IngredientCategory> updateCategory({
    required String id,
    required String name,
  }) async {
    final trimmed = _validateName(name, 'Nama kategori wajib diisi.');
    try {
      final row = await _client
          .from('ingredient_categories')
          .update({'name': trimmed})
          .eq('id', id)
          .select('id, workspace_id, name')
          .single();

      return mapCategoryRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteCategory({required String id}) async {
    try {
      await _client.from('ingredient_categories').delete().eq('id', id);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async {
    try {
      var query = _client
          .from('ingredients')
          .select(_ingredientSelect)
          .eq('workspace_id', workspaceId);
      if (!includeArchived) {
        query = query.eq('is_archived', false);
      }
      final rows = await query.order('name', ascending: true);
      return rows.map(mapIngredientRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Ingredient> getIngredient({required String id}) async {
    try {
      final row = await _client
          .from('ingredients')
          .select(_ingredientSelect)
          .eq('id', id)
          .single();
      return mapIngredientRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Ingredient> createIngredient({
    required String workspaceId,
    required IngredientInput input,
  }) async {
    final payload = buildWritePayload(input)..['workspace_id'] = workspaceId;
    try {
      final row = await _client
          .from('ingredients')
          .insert(payload)
          .select(_ingredientSelect)
          .single();
      return mapIngredientRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Ingredient> updateIngredient({
    required String id,
    required IngredientInput input,
  }) async {
    final payload = buildWritePayload(input);
    try {
      final row = await _client
          .from('ingredients')
          .update(payload)
          .eq('id', id)
          .select(_ingredientSelect)
          .single();
      return mapIngredientRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Ingredient> setArchived({
    required String id,
    required bool isArchived,
  }) async {
    try {
      final row = await _client
          .from('ingredients')
          .update({'is_archived': isArchived})
          .eq('id', id)
          .select(_ingredientSelect)
          .single();
      return mapIngredientRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteIngredient({required String id}) async {
    try {
      await _client.from('ingredients').delete().eq('id', id);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<bool> isUsedInRecipes({required String ingredientId}) async {
    try {
      final rows = await _client
          .from('recipe_items')
          .select('id')
          .eq('ingredient_id', ingredientId)
          .limit(1);
      return rows.isNotEmpty;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<IngredientPriceEntry>> listPriceHistory({
    required String ingredientId,
  }) async {
    try {
      final rows = await _client
          .from('ingredient_price_history')
          .select(_priceHistorySelect)
          .eq('ingredient_id', ingredientId)
          .order('purchased_at', ascending: false)
          .order('created_at', ascending: false);

      return rows.map(mapPriceHistoryRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  /// Validates [IngredientInput] at the repository layer and converts values
  /// into exact DB payloads (numeric strings, never `double`).
  @visibleForTesting
  static Map<String, dynamic> buildWritePayload(IngredientInput input) {
    final trimmedName = _validateName(input.name, 'Nama bahan wajib diisi.');

    if (input.purchasePrice < Decimal.zero) {
      throw const ValidationFailure(
        message: 'Harga beli tidak boleh negatif.',
        actionHint: 'Masukkan harga beli nol atau lebih.',
      );
    }
    if (input.purchaseQtyInput <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Isi kemasan harus lebih besar dari nol.',
        actionHint: 'Masukkan ukuran kemasan bahan yang valid.',
      );
    }
    if (input.wastePct < Decimal.zero || input.wastePct >= Decimal.one) {
      throw const ValidationFailure(
        message: 'Persentase susut harus antara 0% sampai di bawah 100%.',
        actionHint: 'Masukkan angka susut seperti 0 atau 5.',
      );
    }

    final trimmedNote = input.sourceNote?.trim();
    final normalizedNote =
        (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote;
    if (normalizedNote == null) {
      throw ValidationFailure(
        message: input.isEstimate
            ? 'Catatan sumber wajib diisi meski berstatus Estimasi.'
            : 'Data berstatus Aktual wajib menyertakan catatan bukti/sumber.',
        actionHint: input.isEstimate
            ? 'Isi sumber perkiraan (mis. Perkiraan awal atau Wawancara karyawan).'
            : 'Isi catatan bukti (mis. nota & tanggal) atau tandai sebagai Estimasi.',
      );
    }

    final conversion = input.conversion;
    return <String, dynamic>{
      'name': trimmedName,
      'category_id': input.categoryId,
      'base_unit': conversion.baseUnit.dbValue,
      'purchase_price': input.purchasePrice.toString(),
      'purchase_qty_base': conversion.quantityBase.toString(),
      'purchase_qty_input': input.purchaseQtyInput.toString(),
      'purchase_unit_input': input.purchaseUnit.symbol,
      'purchased_at': input.purchasedAt == null
          ? null
          : _formatSqlDate(input.purchasedAt!),
      'waste_pct': input.wastePct.toString(),
      'is_estimate': input.isEstimate,
      'source_note': normalizedNote,
    };
  }

  @visibleForTesting
  static IngredientCategory mapCategoryRow(Map<String, dynamic> row) {
    return IngredientCategory(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      name: row['name'] as String,
    );
  }

  @visibleForTesting
  static Ingredient mapIngredientRow(Map<String, dynamic> row) {
    final categoryObj = row['ingredient_categories'];
    String? categoryName;
    if (categoryObj is Map<String, dynamic>) {
      categoryName = categoryObj['name'] as String?;
    }

    return Ingredient(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      categoryId: row['category_id'] as String?,
      categoryName: categoryName,
      name: row['name'] as String,
      baseUnit: BaseUnit.fromDbValue(row['base_unit'] as String),
      purchasePrice: _parseDecimal(row['purchase_price']),
      purchaseQtyBase: _parseDecimal(row['purchase_qty_base']),
      purchaseQtyInput: row['purchase_qty_input'] == null
          ? null
          : _parseDecimal(row['purchase_qty_input']),
      purchaseUnitInput: row['purchase_unit_input'] as String?,
      purchasedAt: row['purchased_at'] == null
          ? null
          : DateTime.parse(row['purchased_at'] as String),
      wastePct: _parseDecimal(row['waste_pct']),
      isArchived: row['is_archived'] as bool,
      isEstimate: row['is_estimate'] as bool,
      sourceNote: row['source_note'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  @visibleForTesting
  static IngredientPriceEntry mapPriceHistoryRow(Map<String, dynamic> row) {
    return IngredientPriceEntry(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      ingredientId: row['ingredient_id'] as String,
      purchasePrice: _parseDecimal(row['purchase_price']),
      purchaseQtyBase: _parseDecimal(row['purchase_qty_base']),
      purchasedAt: DateTime.parse(row['purchased_at'] as String),
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  static String _validateName(String raw, String message) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ValidationFailure(message: message);
    }
    return trimmed;
  }

  static Decimal _parseDecimal(Object? value) {
    if (value == null) return Decimal.zero;
    return Decimal.parse(value.toString());
  }

  static String _formatSqlDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
