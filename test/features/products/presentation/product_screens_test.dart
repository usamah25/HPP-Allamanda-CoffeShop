import 'dart:typed_data';

import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_detail_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_form_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/recipes/data/recipe_repository.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stub_readiness_repository.dart';

class _StubAuthRepo implements AuthRepository {
  final _user = const AuthUser(id: 'u-1', email: 'owner@allamanda.id');

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() => const Stream.empty();

  @override
  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  }) async =>
      _user;

  @override
  Future<void> signOut() async {}
}

class _StubWorkspaceRepo implements WorkspaceRepository {
  @override
  Future<List<Workspace>> listMyWorkspaces() async => [
        Workspace(
          id: 'ws-1',
          name: 'Allamanda Kopi Bintaro',
          role: WorkspaceRole.owner,
          roundingStep: 1,
          capacityMode: CapacityMode.capacity,
          createdAt: DateTime.utc(2026, 11, 29),
        ),
      ];

  @override
  Future<Workspace> createWorkspace({required String name}) =>
      throw UnimplementedError();

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) =>
      throw UnimplementedError();

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) =>
      throw UnimplementedError();
}

class _FakePhotoPicker implements ProductPhotoPicker {
  _FakePhotoPicker({this.bytesToReturn});

  Uint8List? bytesToReturn;

  @override
  Future<Uint8List?> pickFromGallery() async => bytesToReturn;

  @override
  Future<Uint8List?> pickFromCamera() async => bytesToReturn;
}

class _FakeProductRepository implements ProductRepository {
  _FakeProductRepository({
    List<Product>? initialProducts,
    Set<String>? productsWithHistory,
    this.simulatedPhotoError,
  })  : _products = List.of(initialProducts ?? const []),
        _productsWithHistory = Set.of(productsWithHistory ?? const {});

  final List<Product> _products;
  final Set<String> _productsWithHistory;
  AppFailure? simulatedPhotoError;
  int _seq = 0;

  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      List.unmodifiable(_products);

  @override
  Future<Product> getProduct({required String id}) async =>
      _products.firstWhere((p) => p.id == id);

  @override
  Future<bool> hasCalculationHistory({required String productId}) async =>
      _productsWithHistory.contains(productId);

  @override
  Future<ProductSaveResult> createProduct({
    required String workspaceId,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
  }) async {
    final payload = SupabaseProductRepository.buildWritePayload(input);
    final id = 'prod-${++_seq}';
    final created = Product(
      id: id,
      workspaceId: workspaceId,
      name: payload['name'] as String,
      category: payload['category'] as String?,
      description: payload['description'] as String?,
      photoPath: rawPhotoBytes != null && simulatedPhotoError == null
          ? '$workspaceId/${id}_uuid.webp'
          : null,
      isActive: payload['is_active'] as bool,
      yieldQty: Decimal.parse(payload['yield_qty'] as String),
      yieldLabel: payload['yield_label'] as String,
      createdAt: DateTime.utc(2026, 11, 29),
    );
    _products.add(created);

    if (rawPhotoBytes != null && simulatedPhotoError != null) {
      return ProductSaveResult(
        product: created,
        photoError: simulatedPhotoError,
      );
    }
    return ProductSaveResult(product: created);
  }

  @override
  Future<ProductSaveResult> updateProduct({
    required String id,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
    bool removePhoto = false,
  }) async {
    final payload = SupabaseProductRepository.buildWritePayload(input);
    final idx = _products.indexWhere((p) => p.id == id);
    final old = _products[idx];
    String? nextPhoto = old.photoPath;
    if (removePhoto && rawPhotoBytes == null) {
      nextPhoto = null;
    } else if (rawPhotoBytes != null && simulatedPhotoError == null) {
      nextPhoto = '${old.workspaceId}/${id}_uuid2.webp';
    }
    final updated = Product(
      id: old.id,
      workspaceId: old.workspaceId,
      name: payload['name'] as String,
      category: payload['category'] as String?,
      description: payload['description'] as String?,
      photoPath: nextPhoto,
      isActive: payload['is_active'] as bool,
      yieldQty: Decimal.parse(payload['yield_qty'] as String),
      yieldLabel: payload['yield_label'] as String,
      createdAt: old.createdAt,
    );
    _products[idx] = updated;
    if (rawPhotoBytes != null && simulatedPhotoError != null) {
      return ProductSaveResult(
        product: updated,
        photoError: simulatedPhotoError,
      );
    }
    return ProductSaveResult(product: updated);
  }

  @override
  Future<Product> setActive({
    required String id,
    required bool isActive,
  }) async {
    final idx = _products.indexWhere((p) => p.id == id);
    final old = _products[idx];
    final updated = Product(
      id: old.id,
      workspaceId: old.workspaceId,
      name: old.name,
      category: old.category,
      description: old.description,
      photoPath: old.photoPath,
      isActive: isActive,
      yieldQty: old.yieldQty,
      yieldLabel: old.yieldLabel,
      createdAt: old.createdAt,
    );
    _products[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteProduct({required String id}) async {
    if (_productsWithHistory.contains(id)) {
      throw const ValidationFailure(
        message: 'Menu yang sudah memiliki riwayat HPP tidak dapat dihapus permanen.',
      );
    }
    _products.removeWhere((p) => p.id == id);
  }

  @override
  Future<String> getSignedPhotoUrl({required String photoPath}) async =>
      'https://example.invalid/$photoPath';
}

class _StubRecipeRepo implements RecipeRepository {
  @override
  Future<RecipeMaterialBreakdown> getMaterialBreakdown({
    required String productId,
  }) async {
    return RecipeMaterialBreakdown(
      isPreview: true,
      productId: productId,
      productName: 'Menu',
      yieldQty: Decimal.one,
      yieldLabel: 'gelas',
      items: const [],
      materialTotal: Decimal.zero,
      materialPerUnit: Decimal.zero,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  Widget buildApp(
    _FakeProductRepository repo, {
    ProductPhotoPicker? picker,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
        workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
        readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
        productRepositoryProvider.overrideWithValue(repo),
        recipeRepositoryProvider.overrideWithValue(_StubRecipeRepo()),
        if (picker != null)
          productPhotoPickerProvider.overrideWithValue(picker),
      ],
      child: const AllamandaApp(useGoogleFonts: false),
    );
  }

  group('Products Catalog UI (US-303)', () {
    testWidgets(
      'empty state -> add menu with batch yield -> category suggestion chip -> delete with confirmation',
      (tester) async {
        final repo = _FakeProductRepository();
        await tester.pumpWidget(buildApp(repo));
        await tester.pumpAndSettle();

        // Navigate to Tab Resep (Menu catalog in FASE 3)
        await tester.tap(find.byKey(const Key('nav_tab_resep')));
        await tester.pumpAndSettle();
        expect(find.text('Belum ada menu'), findsOneWidget);

        // Open Add Menu form
        await tester.tap(find.byKey(const Key('products_add_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('product_name_field')),
          'Es Kopi Gula Aren Literan',
        );
        await tester.enterText(
          find.byKey(const Key('product_category_field')),
          'Kopi Susu',
        );
        final formScroll = find
            .descendant(
              of: find.byType(ProductFormScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('product_yield_qty_field')),
          150,
          scrollable: formScroll,
        );
        await tester.enterText(
          find.byKey(const Key('product_yield_qty_field')),
          '10',
        );
        await tester.enterText(
          find.byKey(const Key('product_yield_label_field')),
          'botol',
        );

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('product_submit_button')),
          120,
          scrollable: formScroll,
        );
        await tester.ensureVisible(
          find.byKey(const Key('product_submit_button')),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('product_submit_button')));
        await tester.pumpAndSettle();

        // Back on list: new menu appears with batch yield and Aktif badge
        expect(find.text('Es Kopi Gula Aren Literan'), findsOneWidget);
        expect(find.text('Hasil: 10 botol'), findsOneWidget);
        expect(find.text('Kopi Susu'), findsOneWidget);

        // Open Add Menu again -> category suggestion chip 'Kopi Susu' appears
        await tester.tap(find.byKey(const Key('products_add_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('product_category_chip_Kopi Susu')),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Open Detail -> no calculation history -> Hapus Permanen asks confirmation
        await tester.tap(find.text('Es Kopi Gula Aren Literan'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Menu'), findsOneWidget);
        expect(find.text('10 botol'), findsOneWidget);

        final detailScroll = find
            .descendant(
              of: find.byType(ProductDetailScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('product_delete_button')),
          200,
          scrollable: detailScroll,
        );
        await tester.ensureVisible(find.byKey(const Key('product_delete_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('product_delete_button')));
        await tester.pumpAndSettle();
        expect(find.text('Hapus permanen menu?'), findsOneWidget);

        await tester.tap(find.byKey(const Key('product_delete_confirm_button')));
        await tester.pumpAndSettle();
        expect(find.text('Belum ada menu'), findsOneWidget);
      },
    );

    testWidgets(
      'product with calculation history hides permanent delete and supports deactivation (D-13)',
      (tester) async {
        final existing = Product(
          id: 'prod-hist',
          workspaceId: 'ws-1',
          name: 'Es Kopi Gula Aren',
          category: 'Kopi Susu',
          isActive: true,
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
          createdAt: DateTime.utc(2026, 11, 29),
        );
        final repo = _FakeProductRepository(
          initialProducts: [existing],
          productsWithHistory: {'prod-hist'},
        );

        await tester.pumpWidget(buildApp(repo));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('nav_tab_resep')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Es Kopi Gula Aren'));
        await tester.pumpAndSettle();

        final detailScroll = find
            .descendant(
              of: find.byType(ProductDetailScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.textContaining('riwayat perhitungan HPP'),
          200,
          scrollable: detailScroll,
        );
        expect(find.byKey(const Key('product_delete_button')), findsNothing);
        expect(find.textContaining('riwayat perhitungan HPP'), findsOneWidget);

        // Deactivate menu with confirmation
        await tester.scrollUntilVisible(
          find.byKey(const Key('product_toggle_active_button')),
          -150,
          scrollable: detailScroll,
        );
        await tester.tap(find.byKey(const Key('product_toggle_active_button')));
        await tester.pumpAndSettle();
        expect(find.text('Nonaktifkan menu?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('product_toggle_confirm_button')));
        await tester.pumpAndSettle();

        expect(find.text('Aktifkan Kembali'), findsOneWidget);
      },
    );

    testWidgets(
      'shows clear Indonesian error without losing product data when photo upload/compression fails',
      (tester) async {
        final repo = _FakeProductRepository(
          simulatedPhotoError: const ValidationFailure(
            message: 'Ukuran foto masih melebihi 200 KB setelah dikompresi.',
            actionHint: 'Pilih foto lain atau lanjutkan tanpa foto.',
          ),
        );
        final picker = _FakePhotoPicker(
          bytesToReturn: Uint8List.fromList(List.filled(1024, 9)),
        );

        await tester.pumpWidget(buildApp(repo, picker: picker));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('nav_tab_resep')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('products_add_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('product_name_field')),
          'Matcha Latte',
        );

        final formScroll = find
            .descendant(
              of: find.byType(ProductFormScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('product_pick_gallery_button')),
          200,
          scrollable: formScroll,
        );
        await tester.tap(find.byKey(const Key('product_pick_gallery_button')));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('product_submit_button')),
          200,
          scrollable: formScroll,
        );
        await tester.tap(find.byKey(const Key('product_submit_button')));
        await tester.pumpAndSettle();

        // Product data was safely saved, and clear Indonesian photo error is shown
        expect(
          find.textContaining('Data menu berhasil disimpan, namun foto gagal diproses'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.byKey(const Key('product_continue_without_photo_button')),
          200,
          scrollable: formScroll,
        );
        expect(
          find.byKey(const Key('product_continue_without_photo_button')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('product_continue_without_photo_button')),
        );
        await tester.pumpAndSettle();

        // Matcha Latte is cleanly visible in catalog without corruption
        expect(find.text('Matcha Latte'), findsOneWidget);
      },
    );

    testWidgets(
      'supports Kopi, Non-Kopi, and Makanan (Cireng) with baseline chips and category filter',
      (tester) async {
        final fakeRepo = _FakeProductRepository(
          initialProducts: [
            Product(
              id: 'p-kopi',
              workspaceId: 'ws-1',
              name: 'Es Kopi Gula Aren',
              category: 'Kopi',
              isActive: true,
              yieldQty: Decimal.one,
              yieldLabel: 'gelas',
              createdAt: DateTime(2026, 10, 1),
            ),
            Product(
              id: 'p-nonkopi',
              workspaceId: 'ws-1',
              name: 'Iced Matcha Latte',
              category: 'Non-Kopi',
              isActive: true,
              yieldQty: Decimal.one,
              yieldLabel: 'gelas',
              createdAt: DateTime(2026, 10, 1),
            ),
            Product(
              id: 'p-cireng',
              workspaceId: 'ws-1',
              name: 'Cireng Bumbu Rujak',
              category: 'Makanan',
              isActive: true,
              yieldQty: Decimal.one,
              yieldLabel: 'porsi',
              createdAt: DateTime(2026, 10, 1),
            ),
          ],
        );

        await tester.pumpWidget(buildApp(fakeRepo));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('nav_tab_resep')));
        await tester.pumpAndSettle();

        expect(find.text('Es Kopi Gula Aren'), findsOneWidget);
        expect(find.text('Iced Matcha Latte'), findsOneWidget);
        expect(find.text('Cireng Bumbu Rujak'), findsOneWidget);

        // Filter to Makanan shows only Cireng Bumbu Rujak
        await tester.tap(find.byKey(const Key('products_cat_filter_Makanan')));
        await tester.pumpAndSettle();
        expect(find.text('Cireng Bumbu Rujak'), findsOneWidget);
        expect(find.text('Es Kopi Gula Aren'), findsNothing);
        expect(find.text('Iced Matcha Latte'), findsNothing);

        // Open Add Menu -> baseline chips (Kopi, Non-Kopi, Makanan) are available
        await tester.tap(find.byKey(const Key('products_add_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('product_category_chip_Kopi')), findsOneWidget);
        expect(find.byKey(const Key('product_category_chip_Non-Kopi')), findsOneWidget);
        expect(find.byKey(const Key('product_category_chip_Makanan')), findsOneWidget);
      },
    );
  });
}
