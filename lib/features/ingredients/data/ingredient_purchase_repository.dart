import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Immutable record of one ingredient purchase transaction (`public.ingredient_purchases`).
@immutable
class IngredientPurchaseRecord {
  const IngredientPurchaseRecord({
    required this.id,
    required this.workspaceId,
    required this.ingredientId,
    this.ingredientName,
    required this.baseUnit,
    required this.purchasedAt,
    required this.period,
    required this.qtyInput,
    required this.unitInput,
    required this.qtyBase,
    required this.totalPrice,
    required this.isEstimate,
    this.sourceNote,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String ingredientId;
  final String? ingredientName;
  final BaseUnit baseUnit;
  final DateTime purchasedAt;
  final DateTime period;
  final Decimal qtyInput;
  final String unitInput;
  final Decimal qtyBase;
  final Decimal totalPrice;
  final bool isEstimate;
  final String? sourceNote;
  final DateTime createdAt;

  Decimal get unitCostPerBase => computeDisplayUnitCost(totalPrice, qtyBase);
}

/// Validated input for `record_ingredient_purchase()`.
@immutable
class IngredientPurchaseInput {
  const IngredientPurchaseInput({
    required this.ingredientId,
    required this.qtyInput,
    required this.unitInput,
    required this.totalPrice,
    required this.purchasedAt,
    this.isEstimate = false,
    this.sourceNote,
  });

  final String ingredientId;
  final Decimal qtyInput;
  final InputUnit unitInput;
  final Decimal totalPrice;
  final DateTime purchasedAt;
  final bool isEstimate;
  final String? sourceNote;
}

/// Exact monthly ingredient purchase summary from `ingredient_purchase_summary()`.
@immutable
class IngredientPurchaseSummary {
  const IngredientPurchaseSummary({
    required this.period,
    required this.totalSpent,
    required this.purchaseCount,
    required this.distinctIngredients,
  });

  factory IngredientPurchaseSummary.empty(DateTime period) =>
      IngredientPurchaseSummary(
        period: normalizePeriod(period),
        totalSpent: Decimal.zero,
        purchaseCount: 0,
        distinctIngredients: 0,
      );

  final DateTime period;
  final Decimal totalSpent;
  final int purchaseCount;
  final int distinctIngredients;

  bool get isEmpty => purchaseCount == 0;
}

abstract interface class IngredientPurchaseRepository {
  Future<List<IngredientPurchaseRecord>> listForPeriod({
    required String workspaceId,
    required DateTime period,
  });

  Future<List<IngredientPurchaseRecord>> listForIngredient({
    required String ingredientId,
  });

  Future<IngredientPurchaseSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  });

  Future<String> recordPurchase({
    required String workspaceId,
    required IngredientPurchaseInput input,
  });

  Future<void> deletePurchase({required String id});
}

Decimal _parseExactDecimal(Object? raw) {
  if (raw == null) return Decimal.zero;
  if (raw is Decimal) return raw;
  return Decimal.parse(raw.toString().trim());
}

String _formatDateSql(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

class SupabaseIngredientPurchaseRepository
    implements IngredientPurchaseRepository {
  const SupabaseIngredientPurchaseRepository(this._client);

  final SupabaseClient _client;

  static const _selectCols =
      'id, workspace_id, ingredient_id, purchased_at, period, '
      'qty_input, unit_input, qty_base, total_price, is_estimate, '
      'source_note, created_at, ingredients(name, base_unit)';

  @override
  Future<List<IngredientPurchaseRecord>> listForPeriod({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final rows = await _client
          .from('ingredient_purchases')
          .select(_selectCols)
          .eq('workspace_id', workspaceId)
          .eq('period', formatPeriodSql(period))
          .order('purchased_at', ascending: false)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows)
          .map(mapRow)
          .toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<IngredientPurchaseRecord>> listForIngredient({
    required String ingredientId,
  }) async {
    try {
      final rows = await _client
          .from('ingredient_purchases')
          .select(_selectCols)
          .eq('ingredient_id', ingredientId)
          .order('purchased_at', ascending: false)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows)
          .map(mapRow)
          .toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<IngredientPurchaseSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final raw = await _client.rpc<Object?>(
        'ingredient_purchase_summary',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
      if (raw is! Map) return IngredientPurchaseSummary.empty(period);
      final map = Map<String, dynamic>.from(raw);
      return IngredientPurchaseSummary(
        period: normalizePeriod(period),
        totalSpent: _parseExactDecimal(map['total_spent']),
        purchaseCount: (map['purchase_count'] as num?)?.toInt() ?? 0,
        distinctIngredients:
            (map['distinct_ingredients'] as num?)?.toInt() ?? 0,
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<String> recordPurchase({
    required String workspaceId,
    required IngredientPurchaseInput input,
  }) async {
    try {
      final note = input.sourceNote?.trim();
      final result = await _client.rpc<Object?>(
        'record_ingredient_purchase',
        params: {
          'p_payload': <String, dynamic>{
            'workspace_id': workspaceId,
            'ingredient_id': input.ingredientId,
            'qty_input': input.qtyInput.toString(),
            'unit_input': input.unitInput.symbol,
            'total_price': input.totalPrice.toString(),
            'purchased_at': _formatDateSql(input.purchasedAt),
            'is_estimate': input.isEstimate,
            if (note != null && note.isNotEmpty) 'source_note': note,
          },
        },
      );
      return result.toString();
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deletePurchase({required String id}) async {
    try {
      await _client.rpc<Object?>(
        'delete_ingredient_purchase',
        params: {'p_id': id},
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @visibleForTesting
  static IngredientPurchaseRecord mapRow(Map<String, dynamic> row) {
    final ing = row['ingredients'];
    final ingName = ing is Map ? ing['name'] as String? : null;
    final rawBase = ing is Map ? ing['base_unit'] as String? : 'g';
    return IngredientPurchaseRecord(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      ingredientId: row['ingredient_id'] as String,
      ingredientName: ingName,
      baseUnit: BaseUnit.fromDbValue(rawBase ?? 'g'),
      purchasedAt: DateTime.parse(row['purchased_at'] as String),
      period: DateTime.parse(row['period'] as String),
      qtyInput: _parseExactDecimal(row['qty_input']),
      unitInput: (row['unit_input'] as String?) ?? 'g',
      qtyBase: _parseExactDecimal(row['qty_base']),
      totalPrice: _parseExactDecimal(row['total_price']),
      isEstimate: (row['is_estimate'] as bool?) ?? false,
      sourceNote: row['source_note'] as String?,
      createdAt: row['created_at'] != null
          ? DateTime.parse(row['created_at'] as String)
          : DateTime.now(),
    );
  }
}

final ingredientPurchaseRepositoryProvider =
    Provider<IngredientPurchaseRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseIngredientPurchaseRepository(client);
});

final periodIngredientPurchasesProvider =
    FutureProvider<List<IngredientPurchaseRecord>>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return const [];
  final repo = ref.watch(ingredientPurchaseRepositoryProvider);
  return repo.listForPeriod(workspaceId: workspace.id, period: period);
});

final periodIngredientPurchaseSummaryProvider =
    FutureProvider<IngredientPurchaseSummary>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return IngredientPurchaseSummary.empty(period);
  final repo = ref.watch(ingredientPurchaseRepositoryProvider);
  return repo.getPeriodSummary(workspaceId: workspace.id, period: period);
});

final ingredientPurchasesByItemProvider =
    FutureProvider.family<List<IngredientPurchaseRecord>, String>((
  ref,
  ingredientId,
) async {
  final repo = ref.watch(ingredientPurchaseRepositoryProvider);
  return repo.listForIngredient(ingredientId: ingredientId);
});

final ingredientPurchaseActionsProvider =
    Provider<IngredientPurchaseActions>((ref) {
  return IngredientPurchaseActions(ref);
});

class IngredientPurchaseActions {
  const IngredientPurchaseActions(this._ref);

  final Ref _ref;

  Future<String> record(IngredientPurchaseInput input) async {
    final workspace = _ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = _ref.read(ingredientPurchaseRepositoryProvider);
    final id = await repo.recordPurchase(
      workspaceId: workspace.id,
      input: input,
    );
    _invalidateAll(input.ingredientId);
    return id;
  }

  Future<void> delete({
    required String purchaseId,
    required String ingredientId,
  }) async {
    final repo = _ref.read(ingredientPurchaseRepositoryProvider);
    await repo.deletePurchase(id: purchaseId);
    _invalidateAll(ingredientId);
  }

  void _invalidateAll(String ingredientId) {
    _ref.invalidate(periodIngredientPurchasesProvider);
    _ref.invalidate(periodIngredientPurchaseSummaryProvider);
    _ref.invalidate(ingredientPurchasesByItemProvider(ingredientId));
    _ref.invalidate(ingredientsProvider);
    _ref.invalidate(ingredientDetailProvider(ingredientId));
    _ref.invalidate(ingredientPriceHistoryProvider(ingredientId));
    _ref.invalidate(hppCalculationProvider);
    _ref.invalidate(dataReadinessProvider);
  }
}
