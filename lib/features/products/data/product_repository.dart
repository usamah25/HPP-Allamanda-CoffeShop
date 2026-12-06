import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/media/product_image_compressor.dart';
import 'package:allamanda_hpp/core/utils/uuid_generator.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction hiding Supabase & Storage access for US-303.
abstract interface class ProductRepository {
  Future<List<Product>> listProducts({required String workspaceId});

  Future<Product> getProduct({required String id});

  Future<bool> hasCalculationHistory({required String productId});

  Future<ProductSaveResult> createProduct({
    required String workspaceId,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
  });

  Future<ProductSaveResult> updateProduct({
    required String id,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
    bool removePhoto = false,
  });

  Future<Product> setActive({
    required String id,
    required bool isActive,
  });

  Future<void> deleteProduct({required String id});

  Future<String> getSignedPhotoUrl({required String photoPath});
}

/// Internal DB data source abstraction allowing deterministic unit testing of
/// multi-step DB + Storage failure recovery without live Supabase.
abstract interface class ProductRemoteDataSource {
  Future<List<Map<String, dynamic>>> listProducts({required String workspaceId});
  Future<Map<String, dynamic>> getProduct({required String id});
  Future<Map<String, dynamic>> insertProduct(Map<String, dynamic> payload);
  Future<Map<String, dynamic>> updateProduct({
    required String id,
    required Map<String, dynamic> payload,
  });
  Future<Map<String, dynamic>> updatePhotoPath({
    required String id,
    required String? photoPath,
  });
  Future<Map<String, dynamic>> setActive({
    required String id,
    required bool isActive,
  });
  Future<void> deleteProduct({required String id});
  Future<bool> hasCalculationHistory({required String productId});
}

/// Storage abstraction for private bucket `product-photos`.
abstract interface class ProductPhotoStorage {
  Future<void> upload({
    required String path,
    required Uint8List bytes,
    required String contentType,
  });

  Future<void> remove(List<String> paths);

  Future<String> createSignedUrl({
    required String path,
    int expiresInSeconds = 3600,
  });
}

class SupabaseProductRemoteDataSource implements ProductRemoteDataSource {
  const SupabaseProductRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const _productSelect =
      'id, workspace_id, name, category, description, photo_path, is_active, '
      'yield_qty, yield_label, created_at';

  @override
  Future<List<Map<String, dynamic>>> listProducts({
    required String workspaceId,
  }) async {
    final rows = await _client
        .from('products')
        .select(_productSelect)
        .eq('workspace_id', workspaceId)
        .order('name', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Map<String, dynamic>> getProduct({required String id}) async {
    final row = await _client
        .from('products')
        .select(_productSelect)
        .eq('id', id)
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<Map<String, dynamic>> insertProduct(Map<String, dynamic> payload) async {
    final row = await _client
        .from('products')
        .insert(payload)
        .select(_productSelect)
        .single();
    final mapped = Map<String, dynamic>.from(row);
    await _client.rpc<Object?>(
      'ensure_default_product_activity_usage',
      params: {
        'p_workspace': mapped['workspace_id'],
        'p_product': mapped['id'],
      },
    );
    return mapped;
  }

  @override
  Future<Map<String, dynamic>> updateProduct({
    required String id,
    required Map<String, dynamic> payload,
  }) async {
    final row = await _client
        .from('products')
        .update(payload)
        .eq('id', id)
        .select(_productSelect)
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<Map<String, dynamic>> updatePhotoPath({
    required String id,
    required String? photoPath,
  }) async {
    final row = await _client
        .from('products')
        .update({'photo_path': photoPath})
        .eq('id', id)
        .select(_productSelect)
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<Map<String, dynamic>> setActive({
    required String id,
    required bool isActive,
  }) async {
    final row = await _client
        .from('products')
        .update({'is_active': isActive})
        .eq('id', id)
        .select(_productSelect)
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<void> deleteProduct({required String id}) async {
    await _client.from('products').delete().eq('id', id);
  }

  @override
  Future<bool> hasCalculationHistory({required String productId}) async {
    final rows = await _client
        .from('calculations')
        .select('id')
        .eq('product_id', productId)
        .limit(1);
    return rows.isNotEmpty;
  }
}

class SupabaseProductPhotoStorage implements ProductPhotoStorage {
  const SupabaseProductPhotoStorage(this._client);

  static const String bucketName = 'product-photos';

  final SupabaseClient _client;

  @override
  Future<void> upload({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    await _client.storage.from(bucketName).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
          ),
        );
  }

  @override
  Future<void> remove(List<String> paths) async {
    if (paths.isEmpty) return;
    await _client.storage.from(bucketName).remove(paths);
  }

  @override
  Future<String> createSignedUrl({
    required String path,
    int expiresInSeconds = 3600,
  }) {
    return _client.storage
        .from(bucketName)
        .createSignedUrl(path, expiresInSeconds);
  }
}

class DeviceProductPhotoPicker implements ProductPhotoPicker {
  DeviceProductPhotoPicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pickFromGallery() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    return file?.readAsBytes();
  }

  @override
  Future<Uint8List?> pickFromCamera() async {
    final file = await _picker.pickImage(source: ImageSource.camera);
    return file?.readAsBytes();
  }
}

/// Supabase-backed implementation of [ProductRepository] with failure-safe
/// optional photo compression, UUID object naming, DB-failure cleanup, and
/// non-destructive old-photo deletion (US-303).
class SupabaseProductRepository implements ProductRepository {
  SupabaseProductRepository(
    SupabaseClient client, {
    ProductImageCompressor? compressor,
    UuidGenerator? uuidGenerator,
  }) : this.withDependencies(
          remote: SupabaseProductRemoteDataSource(client),
          storage: SupabaseProductPhotoStorage(client),
          compressor: compressor ?? AdaptiveProductImageCompressor(),
          uuidGenerator: uuidGenerator ?? generateUuidV4,
        );

  @visibleForTesting
  SupabaseProductRepository.withDependencies({
    required ProductRemoteDataSource remote,
    required ProductPhotoStorage storage,
    required ProductImageCompressor compressor,
    UuidGenerator? uuidGenerator,
  })  : _remote = remote,
        _storage = storage,
        _compressor = compressor,
        _uuidGenerator = uuidGenerator ?? generateUuidV4;

  final ProductRemoteDataSource _remote;
  final ProductPhotoStorage _storage;
  final ProductImageCompressor _compressor;
  final UuidGenerator _uuidGenerator;

  @override
  Future<List<Product>> listProducts({required String workspaceId}) async {
    try {
      final rows = await _remote.listProducts(workspaceId: workspaceId);
      return rows.map(mapProductRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Product> getProduct({required String id}) async {
    try {
      final row = await _remote.getProduct(id: id);
      return mapProductRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<bool> hasCalculationHistory({required String productId}) async {
    try {
      return await _remote.hasCalculationHistory(productId: productId);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ProductSaveResult> createProduct({
    required String workspaceId,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
  }) async {
    final payload = buildWritePayload(input)..['workspace_id'] = workspaceId;

    late final Product created;
    try {
      final row = await _remote.insertProduct(payload);
      created = mapProductRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }

    if (rawPhotoBytes == null) {
      return ProductSaveResult(product: created);
    }

    return _attachCompressedPhoto(
      product: created,
      oldPhotoPath: null,
      rawPhotoBytes: rawPhotoBytes,
    );
  }

  @override
  Future<ProductSaveResult> updateProduct({
    required String id,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
    bool removePhoto = false,
  }) async {
    final payload = buildWritePayload(input);

    late final Product existing;
    late final Product saved;
    try {
      existing = mapProductRow(await _remote.getProduct(id: id));
      saved = mapProductRow(
        await _remote.updateProduct(id: id, payload: payload),
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }

    if (rawPhotoBytes != null) {
      return _attachCompressedPhoto(
        product: saved,
        oldPhotoPath: existing.photoPath,
        rawPhotoBytes: rawPhotoBytes,
      );
    }

    if (removePhoto && existing.hasPhoto) {
      late final Product updatedWithoutPhoto;
      try {
        updatedWithoutPhoto = mapProductRow(
          await _remote.updatePhotoPath(id: id, photoPath: null),
        );
      } catch (error) {
        return ProductSaveResult(
          product: saved,
          photoError: AppErrorMapper.map(error),
        );
      }
      // Best-effort cleanup of old photo: never fail or roll back succeeded DB change.
      await _bestEffortRemove(existing.photoPath!);
      return ProductSaveResult(product: updatedWithoutPhoto);
    }

    return ProductSaveResult(product: saved);
  }

  @override
  Future<Product> setActive({
    required String id,
    required bool isActive,
  }) async {
    try {
      final row = await _remote.setActive(id: id, isActive: isActive);
      return mapProductRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteProduct({required String id}) async {
    try {
      final hasHistory = await _remote.hasCalculationHistory(productId: id);
      if (hasHistory) {
        throw const ValidationFailure(
          message: 'Menu yang sudah memiliki riwayat HPP tidak dapat dihapus permanen.',
          actionHint:
              'Gunakan tombol Nonaktifkan Menu agar seluruh riwayat perhitungan tetap terjaga.',
        );
      }

      final existing = mapProductRow(await _remote.getProduct(id: id));
      await _remote.deleteProduct(id: id);

      if (existing.hasPhoto) {
        // Best-effort photo cleanup after DB row deletion succeeded.
        await _bestEffortRemove(existing.photoPath!);
      }
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<String> getSignedPhotoUrl({required String photoPath}) async {
    try {
      return await _storage.createSignedUrl(
        path: photoPath,
        expiresInSeconds: 3600,
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  Future<ProductSaveResult> _attachCompressedPhoto({
    required Product product,
    required String? oldPhotoPath,
    required Uint8List rawPhotoBytes,
  }) async {
    late final CompressedImage compressed;
    try {
      compressed = await _compressor.compress(rawPhotoBytes);
    } catch (error) {
      return ProductSaveResult(
        product: product,
        photoError: AppErrorMapper.map(error),
      );
    }

    final newPath = buildPhotoPath(
      workspaceId: product.workspaceId,
      productId: product.id,
      uuid: _uuidGenerator(),
      extension: compressed.extension,
    );

    try {
      await _storage.upload(
        path: newPath,
        bytes: compressed.bytes,
        contentType: compressed.mimeType,
      );
    } catch (error) {
      return ProductSaveResult(
        product: product,
        photoError: AppErrorMapper.map(error),
      );
    }

    late final Product updatedProduct;
    try {
      final row = await _remote.updatePhotoPath(
        id: product.id,
        photoPath: newPath,
      );
      updatedProduct = mapProductRow(row);
    } catch (error) {
      // DB update failed after Storage upload succeeded -> clean up newly uploaded file.
      await _bestEffortRemove(newPath);
      return ProductSaveResult(
        product: product,
        photoError: AppErrorMapper.map(error),
      );
    }

    // DB update succeeded -> remove previous photo best-effort without rolling back.
    if (oldPhotoPath != null &&
        oldPhotoPath.trim().isNotEmpty &&
        oldPhotoPath != newPath) {
      await _bestEffortRemove(oldPhotoPath);
    }

    return ProductSaveResult(product: updatedProduct);
  }

  Future<void> _bestEffortRemove(String path) async {
    try {
      await _storage.remove([path]);
    } catch (_) {
      // Intentionally ignored so cleanup failures never revert succeeded DB updates.
    }
  }

  /// Builds Storage object path `{workspace_id}/{product_id}_{uuid}.{ext}`.
  @visibleForTesting
  static String buildPhotoPath({
    required String workspaceId,
    required String productId,
    required String uuid,
    required String extension,
  }) {
    return '$workspaceId/${productId}_$uuid.$extension';
  }

  /// Validates [ProductInput] and formats exact DB payload (`NUMERIC` strings, no `double`).
  @visibleForTesting
  static Map<String, dynamic> buildWritePayload(ProductInput input) {
    final trimmedName = input.name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure(
        message: 'Nama menu wajib diisi.',
      );
    }
    if (input.yieldQty <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Hasil per batch harus lebih besar dari nol.',
        actionHint: 'Masukkan jumlah hasil seperti 1 atau 10.',
      );
    }
    final trimmedYieldLabel = input.yieldLabel.trim();
    if (trimmedYieldLabel.isEmpty) {
      throw const ValidationFailure(
        message: 'Satuan hasil per batch wajib diisi.',
        actionHint: 'Contoh: gelas, botol, porsi, atau cup.',
      );
    }

    final trimmedCategory = input.category?.trim();
    final trimmedDescription = input.description?.trim();

    return <String, dynamic>{
      'name': trimmedName,
      'category': (trimmedCategory == null || trimmedCategory.isEmpty)
          ? null
          : trimmedCategory,
      'description': (trimmedDescription == null || trimmedDescription.isEmpty)
          ? null
          : trimmedDescription,
      'is_active': input.isActive,
      'yield_qty': input.yieldQty.toString(),
      'yield_label': trimmedYieldLabel,
    };
  }

  @visibleForTesting
  static Product mapProductRow(Map<String, dynamic> row) {
    return Product(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      name: row['name'] as String,
      category: row['category'] as String?,
      description: row['description'] as String?,
      photoPath: row['photo_path'] as String?,
      isActive: row['is_active'] as bool,
      yieldQty: Decimal.parse(row['yield_qty'].toString()),
      yieldLabel: row['yield_label'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
