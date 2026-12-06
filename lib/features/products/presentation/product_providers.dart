import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/media/product_image_compressor.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final productImageCompressorProvider = Provider<ProductImageCompressor>((ref) {
  return AdaptiveProductImageCompressor();
});

final productPhotoPickerProvider = Provider<ProductPhotoPicker>((ref) {
  return DeviceProductPhotoPicker();
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final compressor = ref.watch(productImageCompressorProvider);
  return SupabaseProductRepository(client, compressor: compressor);
});

final productsProvider =
    AsyncNotifierProvider<ProductsController, List<Product>>(
  ProductsController.new,
);

class ProductsController extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(productRepositoryProvider);
    return repo.listProducts(workspaceId: workspace.id);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(productRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listProducts(workspaceId: workspace.id),
    );
  }

  Future<ProductSaveResult> create(
    ProductInput input, {
    Uint8List? rawPhotoBytes,
  }) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(productRepositoryProvider);
    final result = await repo.createProduct(
      workspaceId: workspace.id,
      input: input,
      rawPhotoBytes: rawPhotoBytes,
    );
    await reload();
    return result;
  }

  Future<ProductSaveResult> updateItem(
    String id,
    ProductInput input, {
    Uint8List? rawPhotoBytes,
    bool removePhoto = false,
  }) async {
    final repo = ref.read(productRepositoryProvider);
    final result = await repo.updateProduct(
      id: id,
      input: input,
      rawPhotoBytes: rawPhotoBytes,
      removePhoto: removePhoto,
    );
    await reload();
    ref.invalidate(productDetailProvider(id));
    return result;
  }

  Future<Product> setActive(String id, {required bool isActive}) async {
    final repo = ref.read(productRepositoryProvider);
    final updated = await repo.setActive(id: id, isActive: isActive);
    await reload();
    ref.invalidate(productDetailProvider(id));
    return updated;
  }

  Future<void> deletePermanent(String id) async {
    final repo = ref.read(productRepositoryProvider);
    await repo.deleteProduct(id: id);
    await reload();
  }
}

/// Baseline coffee shop menu categories shown alongside custom user categories.
const List<String> kDefaultProductCategories = <String>[
  'Kopi',
  'Non-Kopi',
  'Makanan',
];

/// Distinct non-empty category strings combining baseline and workspace menus.
final productCategorySuggestionsProvider = Provider<List<String>>((ref) {
  final products = ref.watch(productsProvider).asData?.value ?? const <Product>[];
  final seenLower = <String>{};
  final result = <String>[];
  for (final preset in kDefaultProductCategories) {
    seenLower.add(preset.toLowerCase());
    result.add(preset);
  }
  final custom = <String>[];
  for (final product in products) {
    final trimmed = product.category?.trim();
    if (trimmed != null &&
        trimmed.isNotEmpty &&
        seenLower.add(trimmed.toLowerCase())) {
      custom.add(trimmed);
    }
  }
  custom.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  result.addAll(custom);
  return List.unmodifiable(result);
});

final productDetailProvider =
    FutureProvider.family<Product, String>((ref, id) async {
  final repo = ref.watch(productRepositoryProvider);
  return repo.getProduct(id: id);
});

final productHasHistoryProvider =
    FutureProvider.family<bool, String>((ref, id) async {
  final repo = ref.watch(productRepositoryProvider);
  return repo.hasCalculationHistory(productId: id);
});

final productSignedPhotoUrlProvider =
    FutureProvider.family<String, String>((ref, photoPath) async {
  final repo = ref.watch(productRepositoryProvider);
  return repo.getSignedPhotoUrl(photoPath: photoPath);
});
