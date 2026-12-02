import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Server-computed material cost line for one ingredient in a product recipe (US-401).
@immutable
class RecipeLineCost {
  const RecipeLineCost({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.qtyBase,
    required this.baseUnit,
    required this.wastePct,
    required this.unitCost,
    required this.lineCost,
    required this.isEstimate,
    required this.isArchived,
  });

  final String id;
  final String ingredientId;
  final String ingredientName;
  final Decimal qtyBase;
  final BaseUnit baseUnit;
  final Decimal wastePct;
  final Decimal unitCost;
  final Decimal lineCost;
  final bool isEstimate;
  final bool isArchived;
}

/// Server-computed recipe material cost preview from `public.recipe_material_breakdown()`.
///
/// Contains ZERO client-side cost arithmetic; all [Decimal] values are parsed
/// strictly from TEXT strings returned by Postgres.
@immutable
class RecipeMaterialBreakdown {
  const RecipeMaterialBreakdown({
    required this.isPreview,
    required this.productId,
    required this.productName,
    required this.yieldQty,
    required this.yieldLabel,
    required this.items,
    required this.materialTotal,
    required this.materialPerUnit,
  });

  final bool isPreview;
  final String productId;
  final String productName;
  final Decimal yieldQty;
  final String yieldLabel;
  final List<RecipeLineCost> items;
  final Decimal materialTotal;
  final Decimal materialPerUnit;

  bool get isEmpty => items.isEmpty;
}

/// User input for adding or updating a recipe ingredient quantity (US-401).
@immutable
class RecipeItemInput {
  const RecipeItemInput({
    required this.productId,
    required this.ingredientId,
    required this.qtyInput,
    required this.inputUnit,
  });

  final String productId;
  final String ingredientId;
  final Decimal qtyInput;
  final InputUnit inputUnit;
}
