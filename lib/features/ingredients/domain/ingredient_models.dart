import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Computes `price / qtyBase` using exact [Rational] scaled only for display helpers.
Decimal computeDisplayUnitCost(Decimal price, Decimal qtyBase) {
  if (qtyBase <= Decimal.zero) return Decimal.zero;
  return (price / qtyBase).toDecimal(scaleOnInfinitePrecision: 6);
}

@immutable
class IngredientCategory {
  const IngredientCategory({
    required this.id,
    required this.workspaceId,
    required this.name,
  });

  final String id;
  final String workspaceId;
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IngredientCategory &&
          id == other.id &&
          workspaceId == other.workspaceId &&
          name == other.name;

  @override
  int get hashCode => Object.hash(id, workspaceId, name);
}

@immutable
class Ingredient {
  const Ingredient({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.baseUnit,
    required this.purchasePrice,
    required this.purchaseQtyBase,
    required this.wastePct,
    required this.isArchived,
    required this.isEstimate,
    required this.createdAt,
    this.categoryId,
    this.categoryName,
    this.purchaseQtyInput,
    this.purchaseUnitInput,
    this.purchasedAt,
    this.sourceNote,
  });

  final String id;
  final String workspaceId;
  final String? categoryId;
  final String? categoryName;
  final String name;
  final BaseUnit baseUnit;
  final Decimal purchasePrice;
  final Decimal purchaseQtyBase;
  final Decimal? purchaseQtyInput;
  final String? purchaseUnitInput;
  final DateTime? purchasedAt;

  /// Stored fraction `0 <= wastePct < 1` (e.g. `0.05` = 5%).
  final Decimal wastePct;
  final bool isArchived;
  final bool isEstimate;
  final String? sourceNote;
  final DateTime createdAt;

  /// Display-only cost per 1 base unit (`Rp/g`, `Rp/ml`, or `Rp/pcs`).
  Decimal get unitCostPerBase =>
      computeDisplayUnitCost(purchasePrice, purchaseQtyBase);

  /// Flags prices older than 30 days as stale (`docs/09 §3`).
  bool isPriceStale({DateTime? now}) {
    final date = purchasedAt;
    if (date == null) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(date).inDays > 30;
  }

  /// Resolves the best [InputUnit] to pre-populate the edit form.
  InputUnit get effectiveInputUnit {
    final unit = purchaseUnitInput;
    if (unit != null) {
      for (final candidate in InputUnit.values) {
        if (candidate.symbol == unit && candidate.baseUnit == baseUnit) {
          return candidate;
        }
      }
    }
    return switch (baseUnit) {
      BaseUnit.g => InputUnit.g,
      BaseUnit.ml => InputUnit.ml,
      BaseUnit.pcs => InputUnit.pcs,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Ingredient &&
          id == other.id &&
          workspaceId == other.workspaceId &&
          categoryId == other.categoryId &&
          categoryName == other.categoryName &&
          name == other.name &&
          baseUnit == other.baseUnit &&
          purchasePrice == other.purchasePrice &&
          purchaseQtyBase == other.purchaseQtyBase &&
          purchaseQtyInput == other.purchaseQtyInput &&
          purchaseUnitInput == other.purchaseUnitInput &&
          purchasedAt == other.purchasedAt &&
          wastePct == other.wastePct &&
          isArchived == other.isArchived &&
          isEstimate == other.isEstimate &&
          sourceNote == other.sourceNote &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
        id,
        workspaceId,
        categoryId,
        name,
        baseUnit,
        purchasePrice,
        purchaseQtyBase,
        wastePct,
        isArchived,
        isEstimate,
        sourceNote,
        createdAt,
      );
}

@immutable
class IngredientPriceEntry {
  const IngredientPriceEntry({
    required this.id,
    required this.workspaceId,
    required this.ingredientId,
    required this.purchasePrice,
    required this.purchaseQtyBase,
    required this.purchasedAt,
    required this.isEstimate,
    required this.createdAt,
    this.sourceNote,
  });

  final String id;
  final String workspaceId;
  final String ingredientId;
  final Decimal purchasePrice;
  final Decimal purchaseQtyBase;
  final DateTime purchasedAt;
  final bool isEstimate;
  final String? sourceNote;
  final DateTime createdAt;

  Decimal get unitCostPerBase =>
      computeDisplayUnitCost(purchasePrice, purchaseQtyBase);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IngredientPriceEntry &&
          id == other.id &&
          workspaceId == other.workspaceId &&
          ingredientId == other.ingredientId &&
          purchasePrice == other.purchasePrice &&
          purchaseQtyBase == other.purchaseQtyBase &&
          purchasedAt == other.purchasedAt &&
          isEstimate == other.isEstimate &&
          sourceNote == other.sourceNote &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
        id,
        workspaceId,
        ingredientId,
        purchasePrice,
        purchaseQtyBase,
        purchasedAt,
        isEstimate,
        sourceNote,
        createdAt,
      );
}

@immutable
class IngredientInput {
  const IngredientInput({
    required this.name,
    required this.purchasePrice,
    required this.purchaseQtyInput,
    required this.purchaseUnit,
    required this.wastePct,
    required this.isEstimate,
    this.categoryId,
    this.purchasedAt,
    this.sourceNote,
  });

  final String name;
  final String? categoryId;
  final Decimal purchasePrice;
  final Decimal purchaseQtyInput;
  final InputUnit purchaseUnit;
  final DateTime? purchasedAt;

  /// Fraction `0 <= wastePct < 1`.
  final Decimal wastePct;
  final bool isEstimate;
  final String? sourceNote;

  UnitConversionResult get conversion => UnitConverter.toBaseUnit(
        quantity: purchaseQtyInput,
        fromUnit: purchaseUnit,
      );
}
