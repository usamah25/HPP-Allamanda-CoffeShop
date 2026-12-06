import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/inline_recipe_section.dart';
import 'package:allamanda_hpp/features/products/presentation/product_photo_box.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Add / edit menu/product screen with optional photo upload (US-303).
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({
    super.key,
    this.productId,
  });

  final String? productId;

  bool get isEditing => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _categoryController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _yieldQtyController = TextEditingController(text: '1');
  final _yieldLabelController = TextEditingController(text: 'gelas');

  String? _persistedProductId;
  bool _isActive = true;
  Uint8List? _pendingPhotoBytes;
  String? _existingPhotoPath;
  bool _removeExistingPhoto = false;
  bool _initializedFromExisting = false;
  bool _initializedRecipeFromExisting = false;
  bool _recipeDirty = false;
  final List<DraftRecipeIngredient> _recipeLines = [];
  final List<({String recipeItemId, String ingredientId})> _removedRecipeLines =
      [];
  bool _isSubmitting = false;
  bool _savedDespitePhotoError = false;
  AppFailure? _failure;

  @override
  void initState() {
    super.initState();
    _persistedProductId = widget.productId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _yieldQtyController.dispose();
    _yieldLabelController.dispose();
    super.dispose();
  }

  void _populateFromExisting(Product existing) {
    if (_initializedFromExisting) return;
    _initializedFromExisting = true;
    _persistedProductId = existing.id;
    _nameController.text = existing.name;
    _categoryController.text = existing.category ?? '';
    _descriptionController.text = existing.description ?? '';
    _yieldQtyController.text = CurrencyFormatter.formatDecimal(
      existing.yieldQty,
      maxFractionDigits: 4,
    );
    _yieldLabelController.text = existing.yieldLabel;
    _isActive = existing.isActive;
    _existingPhotoPath = existing.photoPath;
    _removeExistingPhoto = false;
  }

  Future<void> _pickPhoto({required bool fromCamera}) async {
    setState(() => _failure = null);
    try {
      final picker = ref.read(productPhotoPickerProvider);
      final bytes = fromCamera
          ? await picker.pickFromCamera()
          : await picker.pickFromGallery();
      if (bytes == null || !mounted) return;
      setState(() {
        _pendingPhotoBytes = bytes;
        _removeExistingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failure = const StorageFailure(
          message: 'Gagal memilih foto dari perangkat.',
          actionHint:
              'Periksa izin kamera/galeri atau lanjutkan menyimpan menu tanpa foto.',
        );
      });
    }
  }

  void _clearSelectedPhoto() {
    setState(() {
      _pendingPhotoBytes = null;
      if (_existingPhotoPath != null) {
        _removeExistingPhoto = true;
      }
    });
  }

  void _populateRecipeFromExisting(RecipeMaterialBreakdown breakdown) {
    if (_initializedRecipeFromExisting) return;
    _initializedRecipeFromExisting = true;
    _recipeLines
      ..clear()
      ..addAll(
        breakdown.items.map((line) {
          final unit = switch (line.baseUnit) {
            BaseUnit.g => InputUnit.g,
            BaseUnit.ml => InputUnit.ml,
            BaseUnit.pcs => InputUnit.pcs,
          };
          return DraftRecipeIngredient(
            recipeItemId: line.id,
            ingredientId: line.ingredientId,
            ingredientName: line.ingredientName,
            baseUnit: line.baseUnit,
            qtyInput: line.qtyBase,
            inputUnit: unit,
            unitCostPerBase: line.unitCost,
            wastePct: line.wastePct,
          );
        }),
      );
  }

  Future<void> _submit({bool openHppAfter = false}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    final yieldQty = IndonesianNumberParser.tryParse(_yieldQtyController.text);
    if (yieldQty == null || yieldQty <= Decimal.zero) {
      setState(() {
        _failure = const ValidationFailure(
          message: 'Hasil per batch harus lebih besar dari nol.',
        );
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _failure = null;
      _savedDespitePhotoError = false;
    });

    final input = ProductInput(
      name: _nameController.text,
      category: _categoryController.text,
      description: _descriptionController.text,
      yieldQty: yieldQty,
      yieldLabel: _yieldLabelController.text,
      isActive: _isActive,
    );

    try {
      final controller = ref.read(productsProvider.notifier);
      final targetId = _persistedProductId;
      final ProductSaveResult result;

      if (targetId == null) {
        result = await controller.create(
          input,
          rawPhotoBytes: _pendingPhotoBytes,
        );
      } else {
        result = await controller.updateItem(
          targetId,
          input,
          rawPhotoBytes: _pendingPhotoBytes,
          removePhoto: _removeExistingPhoto && _pendingPhotoBytes == null,
        );
      }

      if (!mounted) return;

      if (_recipeDirty) {
        final recipeMut = ref.read(recipeMutationsProvider);
        for (final removed in _removedRecipeLines) {
          await recipeMut.deleteItem(
            productId: result.product.id,
            ingredientId: removed.ingredientId,
            recipeItemId: removed.recipeItemId,
          );
        }
        for (final line in _recipeLines) {
          await recipeMut.upsertItem(
            input: RecipeItemInput(
              productId: result.product.id,
              ingredientId: line.ingredientId,
              qtyInput: line.qtyInput,
              inputUnit: line.inputUnit,
            ),
            expectedBaseUnit: line.baseUnit,
          );
        }
        _removedRecipeLines.clear();
        _recipeDirty = false;
        ref.invalidate(hppCalculationProvider);
      }

      if (!mounted) return;

      if (result.hasPhotoError) {
        final photoErr = result.photoError!;
        setState(() {
          _persistedProductId = result.product.id;
          _existingPhotoPath = result.product.photoPath;
          _savedDespitePhotoError = true;
          _failure = StorageFailure(
            message:
                'Data menu berhasil disimpan, namun foto gagal diproses: ${photoErr.message}',
            actionHint: photoErr.actionHint ??
                'Anda dapat memilih foto lain atau melanjutkan tanpa foto.',
            code: photoErr.code,
          );
        });
        return;
      }

      if (openHppAfter) {
        context.pushReplacement(
          AppRoutes.hppCalculation(productId: result.product.id),
        );
      } else {
        context.pop();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categorySuggestions = ref.watch(productCategorySuggestionsProvider);

    if (widget.isEditing) {
      final detailAsync = ref.watch(productDetailProvider(widget.productId!));
      return detailAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Ubah Menu')),
          body: const AppLoadingView(message: 'Memuat data menu...'),
        ),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return Scaffold(
            appBar: AppBar(title: const Text('Ubah Menu')),
            body: AppErrorView(
              message: failure.message,
              actionHint: failure.actionHint,
              onRetry: () =>
                  ref.invalidate(productDetailProvider(widget.productId!)),
            ),
          );
        },
        data: (existing) {
          _populateFromExisting(existing);
          final breakdown =
              ref.watch(recipeBreakdownProvider(widget.productId!)).asData?.value;
          if (breakdown != null) {
            _populateRecipeFromExisting(breakdown);
          }
          return _buildFormScaffold(context, categorySuggestions);
        },
      );
    }

    return _buildFormScaffold(context, categorySuggestions);
  }

  Widget _buildFormScaffold(
    BuildContext context,
    List<String> categorySuggestions,
  ) {
    final theme = Theme.of(context);
    final isEditingNow = _persistedProductId != null;
    final hasAnyPhoto = _pendingPhotoBytes != null ||
        (_existingPhotoPath != null &&
            _existingPhotoPath!.isNotEmpty &&
            !_removeExistingPhoto);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: Text(widget.isEditing ? 'Ubah Menu' : 'Tambah Menu'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            AccentTitle(
              prefix: isEditingNow ? 'Perbarui ' : 'Menu ',
              accentWord: isEditingNow ? 'Menu' : 'Baru',
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Nama menu', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              key: const Key('product_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'Mis. Es Kopi Gula Aren, Matcha, atau Cireng',
              ),
              validator: (value) {
                if ((value?.trim() ?? '').isEmpty) {
                  return 'Nama menu wajib diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Kategori menu (opsional)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              key: const Key('product_category_field'),
              controller: _categoryController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'Mis. Kopi, Non-Kopi, Makanan, atau ketik sendiri',
              ),
            ),
            if (categorySuggestions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final suggestion in categorySuggestions)
                    InkWell(
                      key: Key('product_category_chip_$suggestion'),
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      onTap: () {
                        setState(() => _categoryController.text = suggestion);
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius:
                                BorderRadius.circular(AppRadius.button),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Text(
                            suggestion,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text('Hasil per resep / batch', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    key: const Key('product_yield_qty_field'),
                    controller: _yieldQtyController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      hintText: '1 atau 10',
                    ),
                    validator: (value) {
                      final parsed =
                          IndonesianNumberParser.tryParse(value ?? '');
                      if (parsed == null || parsed <= Decimal.zero) {
                        return 'Harus > 0';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    key: const Key('product_yield_label_field'),
                    controller: _yieldLabelController,
                    decoration: const InputDecoration(
                      hintText: 'gelas / botol / porsi',
                    ),
                    validator: (value) {
                      if ((value?.trim() ?? '').isEmpty) {
                        return 'Satuan hasil wajib diisi';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Mendukung angka pecahan atau batch besar (mis. 1 gelas, 10 botol, atau 2,5 liter).',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            InlineRecipeSection(
              lines: _recipeLines,
              allIngredients: ref.watch(ingredientsProvider).asData?.value ??
                  const <Ingredient>[],
              yieldQty: IndonesianNumberParser.tryParse(
                    _yieldQtyController.text,
                  ) ??
                  Decimal.one,
              yieldLabel: _yieldLabelController.text,
              enabled: !_isSubmitting,
              onAddLine: (line) => setState(() {
                _recipeLines.add(line);
                _recipeDirty = true;
              }),
              onEditLine: (idx, updated) => setState(() {
                _recipeLines[idx] = updated;
                _recipeDirty = true;
              }),
              onRemoveLine: (idx) => setState(() {
                final removed = _recipeLines.removeAt(idx);
                if (removed.recipeItemId != null) {
                  _removedRecipeLines.add((
                    recipeItemId: removed.recipeItemId!,
                    ingredientId: removed.ingredientId,
                  ));
                }
                _recipeDirty = true;
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Deskripsi (opsional)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              key: const Key('product_description_field'),
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Catatan singkat menu, ukuran gelas, atau penyajian',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.input),
                border: Border.all(color: AppColors.line),
              ),
              child: SwitchListTile(
                key: const Key('product_active_switch'),
                title: Text(
                  'Status menu aktif',
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  _isActive
                      ? 'Tampil pada daftar menu aktif.'
                      : 'Disembunyikan dari daftar aktif tanpa menghapus riwayat HPP.',
                  style: theme.textTheme.bodySmall,
                ),
                value: _isActive,
                activeThumbColor: AppColors.accent,
                onChanged: (value) => setState(() => _isActive = value),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Foto menu (opsional)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Foto otomatis dikompresi ke WebP (fallback JPEG) maksimal 200 KB sebelum diunggah.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            _PhotoPreviewArea(
              pendingBytes: _pendingPhotoBytes,
              existingPhotoPath:
                  _removeExistingPhoto ? null : _existingPhotoPath,
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    key: const Key('product_pick_gallery_button'),
                    label: 'Pilih Galeri',
                    onPressed: _isSubmitting
                        ? null
                        : () => _pickPhoto(fromCamera: false),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: SecondaryButton(
                    key: const Key('product_pick_camera_button'),
                    label: 'Ambil Kamera',
                    onPressed: _isSubmitting
                        ? null
                        : () => _pickPhoto(fromCamera: true),
                  ),
                ),
              ],
            ),
            if (hasAnyPhoto) ...[
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('product_remove_photo_button'),
                  onPressed: _isSubmitting ? null : _clearSelectedPhoto,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  label: const Text(
                    'Hapus Foto',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              ),
            ],
            if (_failure != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineErrorBanner(
                message: _failure!.message,
                actionHint: _failure!.actionHint,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              key: const Key('product_submit_button'),
              label: isEditingNow ? 'Simpan Perubahan' : 'Simpan Menu',
              isLoading: _isSubmitting,
              onPressed: () => _submit(),
            ),
            if (_recipeLines.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(
                key: const Key('product_submit_and_calc_button'),
                label: 'Simpan & Hitung HPP',
                onPressed: _isSubmitting
                    ? null
                    : () => _submit(openHppAfter: true),
              ),
            ],
            if (_savedDespitePhotoError) ...[
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(
                key: const Key('product_continue_without_photo_button'),
                label: 'Lanjut Tanpa Foto',
                onPressed: _isSubmitting ? null : () => context.pop(),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}

class _PhotoPreviewArea extends StatelessWidget {
  const _PhotoPreviewArea({
    required this.pendingBytes,
    required this.existingPhotoPath,
  });

  final Uint8List? pendingBytes;
  final String? existingPhotoPath;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (pendingBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: SizedBox(
          height: 180,
          width: double.infinity,
          child: Image.memory(
            pendingBytes!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: AppColors.surface,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.image_outlined,
                    size: 28,
                    color: AppColors.accent,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Foto baru dipilih (${(pendingBytes!.length / 1024).ceil()} KB, siap dikompresi)',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (existingPhotoPath != null && existingPhotoPath!.trim().isNotEmpty) {
      return ProductPhotoBox(
        photoPath: existingPhotoPath,
        width: double.infinity,
        height: 180,
        borderRadius: AppRadius.card,
      );
    }

    return Container(
      height: 120,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.line),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.add_a_photo_outlined,
            size: 24,
            color: AppColors.muted,
          ),
          const SizedBox(height: 6),
          Text(
            'Belum ada foto menu (opsional)',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
