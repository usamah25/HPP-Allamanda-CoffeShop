import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/media/product_image_compressor.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockRemote extends Mock implements ProductRemoteDataSource {}

class _MockStorage extends Mock implements ProductPhotoStorage {}

class _MockCompressor extends Mock implements ProductImageCompressor {}

Map<String, dynamic> _productRow({
  String id = 'prod-1',
  String workspaceId = 'ws-1',
  String name = 'Es Kopi Gula Aren',
  String? category = 'Kopi Susu',
  String? description,
  String? photoPath,
  bool isActive = true,
  String yieldQty = '1',
  String yieldLabel = 'gelas',
}) {
  return <String, dynamic>{
    'id': id,
    'workspace_id': workspaceId,
    'name': name,
    'category': category,
    'description': description,
    'photo_path': photoPath,
    'is_active': isActive,
    'yield_qty': yieldQty,
    'yield_label': yieldLabel,
    'created_at': '2026-11-29T00:00:00Z',
  };
}

void main() {
  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(<String>[]);
  });

  late _MockRemote remote;
  late _MockStorage storage;
  late _MockCompressor compressor;
  late SupabaseProductRepository repository;

  const fixedUuid = '11111111-2222-4333-8444-555555555555';

  setUp(() {
    remote = _MockRemote();
    storage = _MockStorage();
    compressor = _MockCompressor();
    repository = SupabaseProductRepository.withDependencies(
      remote: remote,
      storage: storage,
      compressor: compressor,
      uuidGenerator: () => fixedUuid,
    );
  });

  group('SupabaseProductRepository.buildWritePayload', () {
    test('normalizes fields and formats fractional yield_qty as exact Decimal string', () {
      final payload = SupabaseProductRepository.buildWritePayload(
        ProductInput(
          name: '  Es Kopi Literan  ',
          category: '   ',
          description: '  Kemasan botol 1L  ',
          yieldQty: Decimal.parse('2.5'),
          yieldLabel: '  botol  ',
          isActive: true,
        ),
      );

      expect(payload['name'], 'Es Kopi Literan');
      expect(payload['category'], isNull);
      expect(payload['description'], 'Kemasan botol 1L');
      expect(payload['yield_qty'], '2.5');
      expect(payload['yield_label'], 'botol');
      expect(payload['is_active'], true);
    });

    test('rejects blank name, non-positive yield, and blank yield_label', () {
      expect(
        () => SupabaseProductRepository.buildWritePayload(
          ProductInput(
            name: '   ',
            yieldQty: Decimal.one,
            yieldLabel: 'gelas',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseProductRepository.buildWritePayload(
          ProductInput(
            name: 'Kopi',
            yieldQty: Decimal.zero,
            yieldLabel: 'gelas',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseProductRepository.buildWritePayload(
          ProductInput(
            name: 'Kopi',
            yieldQty: Decimal.one,
            yieldLabel: '  ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('Optional photo upload safety (Owner Correction #3)', () {
    final rawPhoto = Uint8List.fromList(List.filled(4096, 7));

    test('uses UUID filename and matching WebP extension and MIME type', () async {
      final compressedBytes = Uint8List.fromList(List.filled(1024, 1));
      const expectedPath = 'ws-1/prod-1_$fixedUuid.webp';

      when(() => remote.insertProduct(any())).thenAnswer(
        (_) async => _productRow(photoPath: null),
      );
      when(() => compressor.compress(any())).thenAnswer(
        (_) async => CompressedImage(
          bytes: compressedBytes,
          format: CompressedImageFormat.webp,
        ),
      );
      when(
        () => storage.upload(
          path: expectedPath,
          bytes: compressedBytes,
          contentType: 'image/webp',
        ),
      ).thenAnswer((_) async {});
      when(
        () => remote.updatePhotoPath(id: 'prod-1', photoPath: expectedPath),
      ).thenAnswer((_) async => _productRow(photoPath: expectedPath));

      final result = await repository.createProduct(
        workspaceId: 'ws-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(result.hasPhotoError, isFalse);
      expect(result.product.photoPath, expectedPath);
      verify(
        () => storage.upload(
          path: expectedPath,
          bytes: compressedBytes,
          contentType: 'image/webp',
        ),
      ).called(1);
    });

    test('uses matching .jpg extension and image/jpeg MIME when JPEG fallback is produced', () async {
      final compressedBytes = Uint8List.fromList(List.filled(1024, 2));
      const expectedPath = 'ws-1/prod-1_$fixedUuid.jpg';

      when(() => remote.insertProduct(any())).thenAnswer(
        (_) async => _productRow(photoPath: null),
      );
      when(() => compressor.compress(any())).thenAnswer(
        (_) async => CompressedImage(
          bytes: compressedBytes,
          format: CompressedImageFormat.jpeg,
        ),
      );
      when(
        () => storage.upload(
          path: expectedPath,
          bytes: compressedBytes,
          contentType: 'image/jpeg',
        ),
      ).thenAnswer((_) async {});
      when(
        () => remote.updatePhotoPath(id: 'prod-1', photoPath: expectedPath),
      ).thenAnswer((_) async => _productRow(photoPath: expectedPath));

      final result = await repository.createProduct(
        workspaceId: 'ws-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(result.hasPhotoError, isFalse);
      expect(result.product.photoPath, expectedPath);
    });

    test('cleans up newly uploaded file if DB photo_path update fails after upload', () async {
      final compressedBytes = Uint8List.fromList(List.filled(1024, 3));
      const oldPath = 'ws-1/prod-1_old-uuid.webp';
      const newPath = 'ws-1/prod-1_$fixedUuid.webp';

      when(() => remote.getProduct(id: 'prod-1')).thenAnswer(
        (_) async => _productRow(photoPath: oldPath),
      );
      when(() => remote.updateProduct(id: 'prod-1', payload: any(named: 'payload')))
          .thenAnswer((_) async => _productRow(photoPath: oldPath));
      when(() => compressor.compress(any())).thenAnswer(
        (_) async => CompressedImage(
          bytes: compressedBytes,
          format: CompressedImageFormat.webp,
        ),
      );
      when(
        () => storage.upload(
          path: newPath,
          bytes: compressedBytes,
          contentType: 'image/webp',
        ),
      ).thenAnswer((_) async {});
      when(
        () => remote.updatePhotoPath(id: 'prod-1', photoPath: newPath),
      ).thenThrow(const PostgrestException(message: 'DB timeout'));
      when(() => storage.remove([newPath])).thenAnswer((_) async {});

      final result = await repository.updateProduct(
        id: 'prod-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(result.hasPhotoError, isTrue);
      // Old photo_path preserved on product (data never corrupted).
      expect(result.product.photoPath, oldPath);
      // Newly uploaded orphan file was cleaned up; old photo was NOT removed.
      verify(() => storage.remove([newPath])).called(1);
      verifyNever(() => storage.remove([oldPath]));
    });

    test('does NOT fail or roll back succeeded photo change when deleting old photo fails', () async {
      final compressedBytes = Uint8List.fromList(List.filled(1024, 4));
      const oldPath = 'ws-1/prod-1_old-uuid.webp';
      const newPath = 'ws-1/prod-1_$fixedUuid.webp';

      when(() => remote.getProduct(id: 'prod-1')).thenAnswer(
        (_) async => _productRow(photoPath: oldPath),
      );
      when(() => remote.updateProduct(id: 'prod-1', payload: any(named: 'payload')))
          .thenAnswer((_) async => _productRow(photoPath: oldPath));
      when(() => compressor.compress(any())).thenAnswer(
        (_) async => CompressedImage(
          bytes: compressedBytes,
          format: CompressedImageFormat.webp,
        ),
      );
      when(
        () => storage.upload(
          path: newPath,
          bytes: compressedBytes,
          contentType: 'image/webp',
        ),
      ).thenAnswer((_) async {});
      when(
        () => remote.updatePhotoPath(id: 'prod-1', photoPath: newPath),
      ).thenAnswer((_) async => _productRow(photoPath: newPath));
      when(() => storage.remove([oldPath])).thenThrow(
        const StorageException('Delete failed', statusCode: '500'),
      );

      final result = await repository.updateProduct(
        id: 'prod-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(result.hasPhotoError, isFalse);
      expect(result.product.photoPath, newPath);
      verify(() => storage.remove([oldPath])).called(1);
    });

    test('preserves saved product and surfaces clear error when compression or upload fails', () async {
      when(() => remote.insertProduct(any())).thenAnswer(
        (_) async => _productRow(photoPath: null),
      );
      when(() => compressor.compress(any())).thenThrow(
        const ValidationFailure(
          message: 'Ukuran foto masih melebihi 200 KB setelah dikompresi.',
        ),
      );

      final compressFailed = await repository.createProduct(
        workspaceId: 'ws-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(compressFailed.product.id, 'prod-1');
      expect(compressFailed.product.photoPath, isNull);
      expect(compressFailed.photoError, isA<ValidationFailure>());
      verifyNever(
        () => storage.upload(
          path: any(named: 'path'),
          bytes: any(named: 'bytes'),
          contentType: any(named: 'contentType'),
        ),
      );

      // Now test upload failure
      final compressedBytes = Uint8List.fromList(List.filled(1024, 5));
      when(() => compressor.compress(any())).thenAnswer(
        (_) async => CompressedImage(
          bytes: compressedBytes,
          format: CompressedImageFormat.webp,
        ),
      );
      when(
        () => storage.upload(
          path: any(named: 'path'),
          bytes: any(named: 'bytes'),
          contentType: any(named: 'contentType'),
        ),
      ).thenThrow(
        const StorageException('Payload too large', statusCode: '413'),
      );

      final uploadFailed = await repository.createProduct(
        workspaceId: 'ws-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        rawPhotoBytes: rawPhoto,
      );

      expect(uploadFailed.product.id, 'prod-1');
      expect(uploadFailed.photoError, isA<StorageFailure>());
      expect(uploadFailed.photoError!.message, contains('300 KB'));
      verifyNever(() => storage.remove(any()));
    });

    test('removePhoto updates DB photo_path to null first and tolerates old-file delete failure', () async {
      const oldPath = 'ws-1/prod-1_old-uuid.webp';
      when(() => remote.getProduct(id: 'prod-1')).thenAnswer(
        (_) async => _productRow(photoPath: oldPath),
      );
      when(() => remote.updateProduct(id: 'prod-1', payload: any(named: 'payload')))
          .thenAnswer((_) async => _productRow(photoPath: oldPath));
      when(() => remote.updatePhotoPath(id: 'prod-1', photoPath: null))
          .thenAnswer((_) async => _productRow(photoPath: null));
      when(() => storage.remove([oldPath])).thenThrow(
        const StorageException('Storage offline'),
      );

      final result = await repository.updateProduct(
        id: 'prod-1',
        input: ProductInput(
          name: 'Es Kopi Gula Aren',
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
        ),
        removePhoto: true,
      );

      expect(result.hasPhotoError, isFalse);
      expect(result.product.photoPath, isNull);
      verify(() => remote.updatePhotoPath(id: 'prod-1', photoPath: null)).called(1);
      verify(() => storage.remove([oldPath])).called(1);
    });
  });

  group('Product deletion guard (D-13)', () {
    test('refuses permanent delete when product already has calculation history', () async {
      when(() => remote.hasCalculationHistory(productId: 'prod-1'))
          .thenAnswer((_) async => true);

      await expectLater(
        repository.deleteProduct(id: 'prod-1'),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            contains('riwayat HPP'),
          ),
        ),
      );
      verifyNever(() => remote.deleteProduct(id: any(named: 'id')));
    });

    test('deletes product without history and best-effort cleans up its photo', () async {
      const photoPath = 'ws-1/prod-1_abc.webp';
      when(() => remote.hasCalculationHistory(productId: 'prod-1'))
          .thenAnswer((_) async => false);
      when(() => remote.getProduct(id: 'prod-1')).thenAnswer(
        (_) async => _productRow(photoPath: photoPath),
      );
      when(() => remote.deleteProduct(id: 'prod-1')).thenAnswer((_) async {});
      when(() => storage.remove([photoPath])).thenAnswer((_) async {});

      await repository.deleteProduct(id: 'prod-1');

      verify(() => remote.deleteProduct(id: 'prod-1')).called(1);
      verify(() => storage.remove([photoPath])).called(1);
    });
  });
}
