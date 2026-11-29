import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Immutable menu/product catalog record (`public.products`, US-303).
///
/// Recipe items (US-401) are intentionally excluded in FASE 3.
@immutable
class Product {
  const Product({
    required this.id,
    required this.workspaceId,
    required this.name,
    this.category,
    this.description,
    this.photoPath,
    required this.isActive,
    required this.yieldQty,
    required this.yieldLabel,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String name;
  final String? category;
  final String? description;
  final String? photoPath;
  final bool isActive;
  final Decimal yieldQty;
  final String yieldLabel;
  final DateTime createdAt;

  /// Human-readable batch yield, e.g. `1 gelas` or `10 botol`.
  String get yieldDisplay {
    final formattedQty = CurrencyFormatter.formatDecimal(
      yieldQty,
      maxFractionDigits: 4,
    );
    return '$formattedQty $yieldLabel';
  }

  bool get hasPhoto => photoPath != null && photoPath!.trim().isNotEmpty;

  @override
  bool operator ==(Object other) {
    return other is Product &&
        other.id == id &&
        other.workspaceId == workspaceId &&
        other.name == name &&
        other.category == category &&
        other.description == description &&
        other.photoPath == photoPath &&
        other.isActive == isActive &&
        other.yieldQty == yieldQty &&
        other.yieldLabel == yieldLabel &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        workspaceId,
        name,
        category,
        description,
        photoPath,
        isActive,
        yieldQty,
        yieldLabel,
        createdAt,
      );
}

/// Validated input payload for creating or updating a menu/product (US-303).
@immutable
class ProductInput {
  const ProductInput({
    required this.name,
    this.category,
    this.description,
    required this.yieldQty,
    required this.yieldLabel,
    this.isActive = true,
  });

  final String name;
  final String? category;
  final String? description;
  final Decimal yieldQty;
  final String yieldLabel;
  final bool isActive;
}

/// Result returned when creating or updating a product with an optional photo.
///
/// If [photoError] is non-null, [product] has already been saved safely without
/// corrupting database data, while the optional photo step reported a clear error.
@immutable
class ProductSaveResult {
  const ProductSaveResult({
    required this.product,
    this.photoError,
  });

  final Product product;
  final AppFailure? photoError;

  bool get hasPhotoError => photoError != null;
}

/// Minimal abstraction over device gallery/camera photo picking for testability.
abstract interface class ProductPhotoPicker {
  Future<Uint8List?> pickFromGallery();
  Future<Uint8List?> pickFromCamera();
}
