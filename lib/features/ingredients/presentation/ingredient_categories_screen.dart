import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Manage workspace ingredient categories (US-301).
class IngredientCategoriesScreen extends ConsumerStatefulWidget {
  const IngredientCategoriesScreen({super.key});

  @override
  ConsumerState<IngredientCategoriesScreen> createState() =>
      _IngredientCategoriesScreenState();
}

class _IngredientCategoriesScreenState
    extends ConsumerState<IngredientCategoriesScreen> {
  AppFailure? _actionError;

  Future<void> _openCategoryDialog({IngredientCategory? existing}) async {
    final submittedName = await showDialog<String>(
      context: context,
      builder: (_) => _CategoryNameDialog(initialName: existing?.name),
    );

    if (submittedName == null) return;
    setState(() => _actionError = null);

    try {
      final notifier = ref.read(ingredientCategoriesProvider.notifier);
      if (existing == null) {
        await notifier.create(submittedName);
      } else {
        await notifier.rename(existing.id, submittedName);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    }
  }

  Future<void> _confirmDelete(IngredientCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus kategori?'),
        content: Text(
          'Kategori "${category.name}" akan dihapus. Bahan baku di dalamnya '
          'tidak ikut terhapus dan hanya menjadi tanpa kategori.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _actionError = null);

    try {
      await ref.read(ingredientCategoriesProvider.notifier).remove(category.id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(ingredientCategoriesProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Kategori Bahan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const AccentTitle(prefix: 'Kelola ', accentWord: 'Kategori'),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Kelompokkan bahan baku agar mudah dicari (mis. Kopi, Susu, Sirup, Kemasan).',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.muted,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            key: const Key('category_add_button'),
            label: 'Tambah Kategori',
            onPressed: () => _openCategoryDialog(),
          ),
          if (_actionError != null) ...[
            const SizedBox(height: AppSpacing.md),
            InlineErrorBanner(
              message: _actionError!.message,
              actionHint: _actionError!.actionHint,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          categoriesAsync.when(
            loading: () => const AppLoadingView(message: 'Memuat kategori...'),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () =>
                    ref.read(ingredientCategoriesProvider.notifier).reload(),
              );
            },
            data: (categories) {
              if (categories.isEmpty) {
                return AppEmptyView(
                  icon: Icons.category_outlined,
                  title: 'Belum ada kategori bahan',
                  description:
                      'Kategori bersifat opsional namun membantu merapikan daftar bahan baku.',
                  actionLabel: 'Tambah Kategori Pertama',
                  onAction: () => _openCategoryDialog(),
                );
              }

              return Column(
                children: [
                  for (final category in categories) ...[
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        title: Text(
                          category.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Ubah kategori',
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              onPressed: () =>
                                  _openCategoryDialog(existing: category),
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 20,
                                color: AppColors.ink,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus kategori',
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              onPressed: () => _confirmDelete(category),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 20,
                                color: AppColors.danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({this.initialName});

  final String? initialName;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: Text(
        widget.initialName == null ? 'Tambah Kategori' : 'Ubah Kategori',
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('category_name_field'),
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Mis. Biji Kopi, Susu, Kemasan',
          ),
          validator: (value) {
            if ((value?.trim() ?? '').isEmpty) {
              return 'Nama kategori wajib diisi';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
        ),
        ElevatedButton(
          key: const Key('category_save_button'),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
