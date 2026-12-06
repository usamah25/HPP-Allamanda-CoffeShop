import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Atomic 100% default ABC activity allocation editor for an expense category.
///
/// Reuses [AllocationMath] so all percentage arithmetic is strictly exact [Decimal].
class CategoryDefaultAllocationScreen extends ConsumerStatefulWidget {
  const CategoryDefaultAllocationScreen({super.key, required this.categoryId});

  final String categoryId;

  @override
  ConsumerState<CategoryDefaultAllocationScreen> createState() =>
      _CategoryDefaultAllocationScreenState();
}

class _CategoryDefaultAllocationScreenState
    extends ConsumerState<CategoryDefaultAllocationScreen> {
  final List<_AllocRowState> _rows = [];
  bool _initialized = false;
  bool _isSaving = false;
  AppFailure? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.controller.dispose();
    }
    super.dispose();
  }

  void _init(ExpenseCategory category, List<({String id, String name})> acts) {
    if (_initialized) return;
    _initialized = true;
    if (category.defaultAllocations.isNotEmpty) {
      for (final a in category.defaultAllocations) {
        _rows.add(
          _AllocRowState(
            activityId: a.activityId,
            controller: TextEditingController(
              text: CurrencyFormatter.formatDecimal(a.sharePct),
            ),
          ),
        );
      }
    } else if (acts.isNotEmpty) {
      _rows.add(
        _AllocRowState(
          activityId: acts.first.id,
          controller: TextEditingController(text: '100'),
        ),
      );
    }
  }

  Decimal get _totalPct => AllocationMath.sum(
        _rows
            .map(
              (r) =>
                  IndonesianNumberParser.tryParse(r.controller.text) ??
                  Decimal.zero,
            )
            .toList(),
      );

  void _autoBalanceLast() {
    if (_rows.isEmpty) return;
    final preceding = <Decimal>[];
    for (var i = 0; i < _rows.length - 1; i++) {
      preceding.add(
        IndonesianNumberParser.tryParse(_rows[i].controller.text) ??
            Decimal.zero,
      );
    }
    final remaining = AllocationMath.remainingForLastRow(preceding);
    setState(() {
      _rows.last.controller.text = remaining > Decimal.zero
          ? CurrencyFormatter.formatDecimal(remaining)
          : '0';
    });
  }

  Future<void> _save({bool clear = false}) async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final items = <AllocationDraftItem>[];
      if (!clear) {
        for (final row in _rows) {
          final pct = IndonesianNumberParser.tryParse(row.controller.text);
          if (row.activityId == null || pct == null) {
            throw const ValidationFailure(
              message: 'Lengkapi aktivitas dan persentase pada semua baris.',
            );
          }
          items.add(
            AllocationDraftItem(activityId: row.activityId!, sharePct: pct),
          );
        }
        // Validate exact 100% before hitting RPC.
        AllocationMath.buildRpcItems(items);
      }

      await ref
          .read(expenseCategoriesProvider.notifier)
          .saveDefaultAllocations(
            categoryId: widget.categoryId,
            items: items,
          );
      if (!mounted) return;
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(expenseCategoriesProvider);
    final actsAsync = ref.watch(activitiesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Alokasi Default Kategori'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: catsAsync.when(
        loading: () => const AppLoadingView(message: 'Memuat kategori...'),
        error: (err, _) {
          final f = AppErrorMapper.map(err);
          return AppErrorView(message: f.message, actionHint: f.actionHint);
        },
        data: (cats) {
          final category =
              cats.where((c) => c.id == widget.categoryId).firstOrNull;
          if (category == null) {
            return const AppErrorView(
              message: 'Kategori pengeluaran tidak ditemukan.',
            );
          }
          final acts = (actsAsync.asData?.value ?? const [])
              .map((a) => (id: a.id, name: a.name))
              .toList(growable: false);
          if (acts.isEmpty) {
            return const AppEmptyView(
              icon: Icons.tune_outlined,
              title: 'Belum ada aktivitas ABC',
              description:
                  'Buat aktivitas ABC terlebih dahulu (tab Biaya → Pengaturan ABC → '
                  'Aktivitas) sebelum mengatur alokasi default kategori.',
            );
          }

          _init(category, acts);
          final sum = _totalPct;
          final isExact100 = _rows.isNotEmpty && sum == AllocationMath.hundred;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              BracketCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionMicroLabel('Kategori'),
                    const SizedBox(height: 4),
                    Text(category.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      'Template ini otomatis disalin saat transaksi baru membuat '
                      'pool biaya sumber daya ABC pada periode baru.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Total: ${CurrencyFormatter.formatDecimal(sum)}%',
                      key: const Key('cat_alloc_total_label'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: isExact100 ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                InlineErrorBanner(
                  message: _error!.message,
                  actionHint: _error!.actionHint,
                ),
              ],
              const SizedBox(height: 16),
              for (var i = 0; i < _rows.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          key: Key('cat_alloc_act_$i'),
                          initialValue: _rows[i].activityId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Aktivitas ABC',
                          ),
                          items: [
                            for (final a in acts)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  a.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _rows[i].activityId = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: Key('cat_alloc_pct_$i'),
                          controller: _rows[i].controller,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Porsi',
                            suffixText: '%',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus baris',
                        onPressed: () => setState(() {
                          _rows[i].controller.dispose();
                          _rows.removeAt(i);
                        }),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  TextButton.icon(
                    key: const Key('cat_alloc_add_row'),
                    onPressed: () {
                      final used = _rows
                          .map((r) => r.activityId)
                          .whereType<String>()
                          .toSet();
                      final next =
                          acts.where((a) => !used.contains(a.id)).firstOrNull;
                      setState(() {
                        final rem = AllocationMath.remainingForLastRow(
                          _rows
                              .map(
                                (r) =>
                                    IndonesianNumberParser.tryParse(
                                      r.controller.text,
                                    ) ??
                                    Decimal.zero,
                              )
                              .toList(),
                        );
                        _rows.add(
                          _AllocRowState(
                            activityId: next?.id ?? acts.first.id,
                            controller: TextEditingController(
                              text: rem > Decimal.zero
                                  ? CurrencyFormatter.formatDecimal(rem)
                                  : '',
                            ),
                          ),
                        );
                      });
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Tambah Baris'),
                  ),
                  const Spacer(),
                  if (_rows.isNotEmpty)
                    TextButton(
                      key: const Key('cat_alloc_balance_btn'),
                      onPressed: _autoBalanceLast,
                      child: const Text('Genapkan 100%'),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                key: const Key('cat_alloc_save_btn'),
                label: 'Simpan Template 100%',
                isLoading: _isSaving,
                onPressed: _isSaving || !isExact100 ? null : () => _save(),
              ),
              if (category.defaultAllocations.isNotEmpty) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  key: const Key('cat_alloc_clear_btn'),
                  label: 'Kosongkan Template Default',
                  onPressed: _isSaving ? null : () => _save(clear: true),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AllocRowState {
  _AllocRowState({required this.activityId, required this.controller});

  String? activityId;
  final TextEditingController controller;
}
