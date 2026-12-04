import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/media/product_image_compressor.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for operational expense management (Phase 7).
///
/// HARD RULES:
/// - Writes to `public.expenses` MUST go strictly through atomic RPCs `save_expense`
///   and `delete_expense` (direct client INSERT/UPDATE/DELETE is blocked by RLS).
/// - Summary & reconciliation numeric values are parsed strictly from `TEXT` via `Decimal.parse`.
abstract interface class ExpenseRepository {
  Future<List<ExpenseCategory>> listCategories({
    required String workspaceId,
    bool includeInactive = true,
  });

  Future<int> seedDefaultCategories({required String workspaceId});

  Future<ExpenseCategory> createCategory({
    required String workspaceId,
    required ExpenseCategoryInput input,
  });

  Future<ExpenseCategory> updateCategory({
    required String categoryId,
    required ExpenseCategoryInput input,
  });

  Future<ExpenseCategory> setCategoryActive({
    required String categoryId,
    required bool isActive,
  });

  Future<void> saveCategoryDefaultAllocations({
    required String categoryId,
    required List<AllocationDraftItem> items,
  });

  Future<List<ExpenseRecord>> listExpenses({
    required String workspaceId,
    required DateTime period,
    String? categoryId,
    ExpenseClassification? classification,
    String? search,
  });

  Future<List<ExpenseRecord>> listAllExpenses({
    required String workspaceId,
  });

  Future<ExpenseRecord> getExpense({required String id});

  Future<ExpenseRecord> saveExpense({
    required String workspaceId,
    required ExpenseInput input,
    Uint8List? newReceiptBytes,
  });

  Future<void> deleteExpense({required String id});

  Future<String?> createReceiptSignedUrl(String receiptPath);

  Future<List<RecurringExpenseTemplate>> listRecurringTemplates({
    required String workspaceId,
  });

  Future<RecurringExpenseTemplate> createRecurringTemplate({
    required String workspaceId,
    required RecurringExpenseInput input,
  });

  Future<RecurringExpenseTemplate> updateRecurringTemplate({
    required String templateId,
    required RecurringExpenseInput input,
  });

  Future<void> deleteRecurringTemplate({required String templateId});

  Future<int> applyRecurringExpenses({
    required String workspaceId,
    required DateTime period,
    List<String>? templateIds,
  });

  Future<ExpensePeriodSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  });

  Future<FullCostReconciliation> getFullCostReconciliation({
    required String workspaceId,
    required DateTime period,
  });

  /// Copies checked & editable previous-month expenses into [targetPeriod] as initial estimates.
  Future<int> copyExpensesToPeriod({
    required String workspaceId,
    required DateTime targetPeriod,
    required List<CopyExpenseItemInput> items,
  });

  /// Returns `seed_simulation` vs `user_entry` counts for a single accounting period.
  Future<PeriodDataOrigin> getPeriodDataOrigin({
    required String workspaceId,
    required DateTime period,
  });
}

class SupabaseExpenseRepository implements ExpenseRepository {
  SupabaseExpenseRepository(
    this._client, {
    ProductImageCompressor? imageCompressor,
  }) : _imageCompressor = imageCompressor ?? AdaptiveProductImageCompressor();

  final SupabaseClient _client;
  final ProductImageCompressor _imageCompressor;

  static const String receiptBucket = 'expense-receipts';

  static const _categorySelect =
      'id, workspace_id, name, default_classification, description, '
      'is_system_preset, is_active, sort_order, '
      'expense_category_default_allocations(category_id, activity_id, share_pct, activities(name))';

  static const _expenseSelect =
      'id, workspace_id, category_id, name, classification, amount, '
      'transaction_date, period, payment_method, notes, receipt_path, '
      'is_estimate, source_note, allocation_mode, resource_cost_id, '
      'recurring_template_id, source_type, copied_from_expense_id, '
      'created_at, expense_categories(name)';

  static const _templateSelect =
      'id, workspace_id, category_id, name, classification, default_amount, '
      'payment_method, day_of_month, allocation_mode, is_estimate_default, '
      'source_note_default, notes, is_active, expense_categories(name)';

  @override
  Future<List<ExpenseCategory>> listCategories({
    required String workspaceId,
    bool includeInactive = true,
  }) async {
    try {
      var query = _client
          .from('expense_categories')
          .select(_categorySelect)
          .eq('workspace_id', workspaceId);
      if (!includeInactive) {
        query = query.eq('is_active', true);
      }
      final rows = await query
          .order('sort_order', ascending: true)
          .order('name', ascending: true);
      return rows.map(mapCategoryRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<int> seedDefaultCategories({required String workspaceId}) async {
    try {
      final result = await _client.rpc<Object?>(
        'seed_default_expense_categories',
        params: {'p_workspace': workspaceId},
      );
      return (result as num?)?.toInt() ?? 0;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpenseCategory> createCategory({
    required String workspaceId,
    required ExpenseCategoryInput input,
  }) async {
    final trimmed = input.name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Nama kategori wajib diisi.');
    }
    try {
      final row = await _client
          .from('expense_categories')
          .insert({
            'workspace_id': workspaceId,
            'name': trimmed,
            'default_classification': input.defaultClassification.dbValue,
            'description': (input.description?.trim().isEmpty ?? true)
                ? null
                : input.description!.trim(),
          })
          .select(_categorySelect)
          .single();
      final created = mapCategoryRow(row);
      if (created.defaultClassification.isAbcEligible) {
        try {
          await _client.rpc<void>(
            'ensure_default_category_allocation',
            params: {
              'p_workspace': created.workspaceId,
              'p_category': created.id,
            },
          );
        } catch (_) {
          // Non-blocking if workspace has no activities yet.
        }
      }
      return created;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpenseCategory> updateCategory({
    required String categoryId,
    required ExpenseCategoryInput input,
  }) async {
    final trimmed = input.name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Nama kategori wajib diisi.');
    }
    try {
      final row = await _client
          .from('expense_categories')
          .update({
            'name': trimmed,
            'default_classification': input.defaultClassification.dbValue,
            'description': (input.description?.trim().isEmpty ?? true)
                ? null
                : input.description!.trim(),
          })
          .eq('id', categoryId)
          .select(_categorySelect)
          .single();
      final created = mapCategoryRow(row);
      if (created.defaultClassification.isAbcEligible) {
        try {
          await _client.rpc<void>(
            'ensure_default_category_allocation',
            params: {
              'p_workspace': created.workspaceId,
              'p_category': created.id,
            },
          );
        } catch (_) {
          // Non-blocking if workspace has no activities yet.
        }
      }
      return created;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpenseCategory> setCategoryActive({
    required String categoryId,
    required bool isActive,
  }) async {
    try {
      final row = await _client
          .from('expense_categories')
          .update({'is_active': isActive})
          .eq('id', categoryId)
          .select(_categorySelect)
          .single();
      final created = mapCategoryRow(row);
      if (created.defaultClassification.isAbcEligible) {
        try {
          await _client.rpc<void>(
            'ensure_default_category_allocation',
            params: {
              'p_workspace': created.workspaceId,
              'p_category': created.id,
            },
          );
        } catch (_) {
          // Non-blocking if workspace has no activities yet.
        }
      }
      return created;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> saveCategoryDefaultAllocations({
    required String categoryId,
    required List<AllocationDraftItem> items,
  }) async {
    final rpcItems = items.isEmpty
        ? const <Map<String, dynamic>>[]
        : AllocationMath.buildRpcItems(items);
    try {
      await _client.rpc<void>(
        'save_category_default_allocations',
        params: {
          'p_category': categoryId,
          'p_items': rpcItems,
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<ExpenseRecord>> listExpenses({
    required String workspaceId,
    required DateTime period,
    String? categoryId,
    ExpenseClassification? classification,
    String? search,
  }) async {
    try {
      var query = _client
          .from('expenses')
          .select(_expenseSelect)
          .eq('workspace_id', workspaceId)
          .eq('period', formatPeriodSql(period));
      if (categoryId != null && categoryId.isNotEmpty) {
        query = query.eq('category_id', categoryId);
      }
      if (classification != null) {
        query = query.eq('classification', classification.dbValue);
      }
      final rows = await query
          .order('transaction_date', ascending: false)
          .order('created_at', ascending: false);

      var records = rows.map(mapExpenseRow).toList(growable: false);
      final q = search?.trim().toLowerCase() ?? '';
      if (q.isNotEmpty) {
        records = records
            .where(
              (r) =>
                  r.name.toLowerCase().contains(q) ||
                  (r.categoryName?.toLowerCase().contains(q) ?? false) ||
                  (r.sourceNote?.toLowerCase().contains(q) ?? false) ||
                  (r.notes?.toLowerCase().contains(q) ?? false),
            )
            .toList(growable: false);
      }
      return records;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<ExpenseRecord>> listAllExpenses({
    required String workspaceId,
  }) async {
    try {
      final rows = await _client
          .from('expenses')
          .select(_expenseSelect)
          .eq('workspace_id', workspaceId)
          .order('period', ascending: false)
          .order('transaction_date', ascending: false);
      return rows.map(mapExpenseRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpenseRecord> getExpense({required String id}) async {
    try {
      final row = await _client
          .from('expenses')
          .select(_expenseSelect)
          .eq('id', id)
          .single();
      return mapExpenseRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpenseRecord> saveExpense({
    required String workspaceId,
    required ExpenseInput input,
    Uint8List? newReceiptBytes,
  }) async {
    String? uploadedPath;
    var effectiveInput = input;

    if (newReceiptBytes != null) {
      final compressed = await _imageCompressor.compress(newReceiptBytes);
      final stamp = DateTime.now().toUtc().microsecondsSinceEpoch;
      final path = '$workspaceId/$stamp.${compressed.extension}';
      try {
        await _client.storage.from(receiptBucket).uploadBinary(
              path,
              compressed.bytes,
              fileOptions: FileOptions(
                contentType: compressed.mimeType,
                upsert: true,
              ),
            );
        uploadedPath = path;
      } catch (error) {
        throw AppErrorMapper.map(error);
      }

      effectiveInput = ExpenseInput(
        id: input.id,
        categoryId: input.categoryId,
        name: input.name,
        classification: input.classification,
        amount: input.amount,
        transactionDate: input.transactionDate,
        period: input.period,
        paymentMethod: input.paymentMethod,
        notes: input.notes,
        receiptPath: uploadedPath,
        includeReceiptPath: true,
        isEstimate: input.isEstimate,
        sourceNote: input.sourceNote,
        allocationMode: input.allocationMode,
        recurringTemplateId: input.recurringTemplateId,
        inlineAllocations: input.inlineAllocations,
      );
    }

    final payload = ExpenseAggregator.buildSaveExpensePayload(
      workspaceId: workspaceId,
      input: effectiveInput,
    );

    try {
      if (effectiveInput.classification.isAbcEligible) {
        try {
          await _client.rpc<void>(
            'ensure_default_category_allocation',
            params: {
              'p_workspace': workspaceId,
              'p_category': effectiveInput.categoryId,
            },
          );
          await _client.rpc<Object?>(
            'ensure_period_capacities',
            params: {
              'p_workspace': workspaceId,
              'p_period': formatPeriodSql(effectiveInput.period),
            },
          );
        } catch (_) {
          // Best-effort helper for new custom categories / future months.
        }
      }
      final expenseId = await _client.rpc<String>(
        'save_expense',
        params: {'p_payload': payload},
      );
      return getExpense(id: expenseId);
    } catch (error) {
      // D-17 cleanup: remove orphan receipt if database RPC fails.
      if (uploadedPath != null) {
        try {
          await _client.storage.from(receiptBucket).remove([uploadedPath]);
        } catch (_) {
          // Best-effort cleanup; surface the primary DB failure.
        }
      }
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteExpense({required String id}) async {
    String? oldReceiptPath;
    try {
      final existing = await getExpense(id: id);
      oldReceiptPath = existing.receiptPath;
    } catch (_) {
      oldReceiptPath = null;
    }

    try {
      await _client.rpc<void>(
        'delete_expense',
        params: {'p_expense': id},
      );
      if (oldReceiptPath != null && oldReceiptPath.trim().isNotEmpty) {
        try {
          await _client.storage.from(receiptBucket).remove([oldReceiptPath]);
        } catch (_) {
          // Best-effort receipt file cleanup after atomic DB delete.
        }
      }
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<String?> createReceiptSignedUrl(String receiptPath) async {
    final trimmed = receiptPath.trim();
    if (trimmed.isEmpty) return null;
    try {
      return await _client.storage
          .from(receiptBucket)
          .createSignedUrl(trimmed, 3600);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<RecurringExpenseTemplate>> listRecurringTemplates({
    required String workspaceId,
  }) async {
    try {
      final rows = await _client
          .from('recurring_expense_templates')
          .select(_templateSelect)
          .eq('workspace_id', workspaceId)
          .order('day_of_month', ascending: true)
          .order('name', ascending: true);
      return rows.map(mapTemplateRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<RecurringExpenseTemplate> createRecurringTemplate({
    required String workspaceId,
    required RecurringExpenseInput input,
  }) async {
    final payload = buildTemplatePayload(input)..['workspace_id'] = workspaceId;
    try {
      final row = await _client
          .from('recurring_expense_templates')
          .insert(payload)
          .select(_templateSelect)
          .single();
      return mapTemplateRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<RecurringExpenseTemplate> updateRecurringTemplate({
    required String templateId,
    required RecurringExpenseInput input,
  }) async {
    final payload = buildTemplatePayload(input);
    try {
      final row = await _client
          .from('recurring_expense_templates')
          .update(payload)
          .eq('id', templateId)
          .select(_templateSelect)
          .single();
      return mapTemplateRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteRecurringTemplate({required String templateId}) async {
    try {
      await _client
          .from('recurring_expense_templates')
          .delete()
          .eq('id', templateId);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<int> applyRecurringExpenses({
    required String workspaceId,
    required DateTime period,
    List<String>? templateIds,
  }) async {
    try {
      final result = await _client.rpc<Object?>(
        'apply_recurring_expenses',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
          'p_template_ids': ?templateIds,
        },
      );
      return (result as num?)?.toInt() ?? 0;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ExpensePeriodSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final raw = await _client.rpc<Object?>(
        'expense_period_summary',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
      if (raw is! Map) {
        return ExpensePeriodSummary.empty(period);
      }
      return mapSummaryJson(Map<String, dynamic>.from(raw));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<FullCostReconciliation> getFullCostReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final raw = await _client.rpc<Object?>(
        'full_cost_reconciliation',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
      if (raw is! Map) {
        throw const DatabaseFailure(
          message: 'Respons rekonsiliasi biaya lengkap tidak valid.',
        );
      }
      return mapFullReconciliationJson(Map<String, dynamic>.from(raw));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<int> copyExpensesToPeriod({
    required String workspaceId,
    required DateTime targetPeriod,
    required List<CopyExpenseItemInput> items,
  }) async {
    if (items.isEmpty) return 0;
    try {
      final result = await _client.rpc<Object?>(
        'copy_expenses_to_period',
        params: {
          'p_workspace': workspaceId,
          'p_target_period': formatPeriodSql(targetPeriod),
          'p_items': items.map((e) => e.toRpcJson()).toList(growable: false),
        },
      );
      return (result as num?)?.toInt() ?? 0;
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<PeriodDataOrigin> getPeriodDataOrigin({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final raw = await _client.rpc<Object?>(
        'period_data_origin',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
      if (raw is! Map) return PeriodDataOrigin.empty(period);
      return mapPeriodDataOriginJson(Map<String, dynamic>.from(raw));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @visibleForTesting
  static PeriodDataOrigin mapPeriodDataOriginJson(Map<String, dynamic> json) {
    return PeriodDataOrigin(
      period: DateTime.parse(json['period'] as String),
      expenseSeedCount: (json['expense_seed_count'] as num?)?.toInt() ?? 0,
      expenseUserCount: (json['expense_user_count'] as num?)?.toInt() ?? 0,
      calcSeedCount: (json['calc_seed_count'] as num?)?.toInt() ?? 0,
      calcUserCount: (json['calc_user_count'] as num?)?.toInt() ?? 0,
    );
  }

  @visibleForTesting
  static Map<String, dynamic> buildTemplatePayload(
    RecurringExpenseInput input,
  ) {
    final name = input.name.trim();
    if (name.isEmpty) {
      throw const ValidationFailure(message: 'Nama pos rutin wajib diisi.');
    }
    if (input.defaultAmount <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Nominal pengeluaran harus lebih dari 0.',
      );
    }
    if (input.dayOfMonth < 1 || input.dayOfMonth > 28) {
      throw const ValidationFailure(
        message: 'Tanggal jatuh tempo rutin harus antara 1 sampai 28.',
      );
    }
    final note = input.sourceNoteDefault.trim();
    if (note.isEmpty) {
      throw const ValidationFailure(
        message: 'Catatan sumber default wajib diisi.',
      );
    }
    return <String, dynamic>{
      'category_id': input.categoryId,
      'name': name,
      'classification': input.classification.dbValue,
      'default_amount': input.defaultAmount.toString(),
      'payment_method': input.paymentMethod.dbValue,
      'day_of_month': input.dayOfMonth,
      'allocation_mode': input.classification.isAbcEligible
          ? input.allocationMode.dbValue
          : ExpenseAllocationMode.categoryPool.dbValue,
      'is_estimate_default': input.isEstimateDefault,
      'source_note_default': note,
      'notes': (input.notes?.trim().isEmpty ?? true) ? null : input.notes!.trim(),
      'is_active': input.isActive,
    };
  }

  @visibleForTesting
  static ExpenseCategory mapCategoryRow(Map<String, dynamic> row) {
    final rawAllocs =
        (row['expense_category_default_allocations'] as List<dynamic>? ??
            const <dynamic>[]);
    final allocs = rawAllocs.map((entry) {
      final map = Map<String, dynamic>.from(entry as Map);
      final act = map['activities'];
      final actName =
          act is Map<String, dynamic> ? act['name'] as String? : null;
      return CategoryDefaultAllocation(
        categoryId: (map['category_id'] as String?) ?? (row['id'] as String),
        activityId: map['activity_id'] as String,
        activityName: actName,
        sharePct: _parseExactDecimal(map['share_pct']),
      );
    }).toList(growable: false);

    return ExpenseCategory(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      name: row['name'] as String,
      defaultClassification: ExpenseClassification.fromDbValue(
        row['default_classification'] as String?,
      ),
      description: row['description'] as String?,
      isSystemPreset: (row['is_system_preset'] as bool?) ?? false,
      isActive: (row['is_active'] as bool?) ?? true,
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 100,
      defaultAllocations: allocs,
    );
  }

  @visibleForTesting
  static ExpenseRecord mapExpenseRow(Map<String, dynamic> row) {
    final cat = row['expense_categories'];
    final catName = cat is Map ? cat['name'] as String? : null;
    return ExpenseRecord(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      categoryId: row['category_id'] as String,
      categoryName: catName,
      name: row['name'] as String,
      classification: ExpenseClassification.fromDbValue(
        row['classification'] as String?,
      ),
      amount: _parseExactDecimal(row['amount']),
      transactionDate: DateTime.parse(row['transaction_date'] as String),
      period: DateTime.parse(row['period'] as String),
      paymentMethod: PaymentMethod.fromDbValue(row['payment_method'] as String?),
      notes: row['notes'] as String?,
      receiptPath: row['receipt_path'] as String?,
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
      allocationMode: ExpenseAllocationMode.fromDbValue(
        row['allocation_mode'] as String?,
      ),
      resourceCostId: row['resource_cost_id'] as String?,
      recurringTemplateId: row['recurring_template_id'] as String?,
      sourceType: RecordSourceType.fromDbValue(row['source_type'] as String?),
      copiedFromExpenseId: row['copied_from_expense_id'] as String?,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)
          : null,
    );
  }

  @visibleForTesting
  static RecurringExpenseTemplate mapTemplateRow(Map<String, dynamic> row) {
    final cat = row['expense_categories'];
    final catName = cat is Map ? cat['name'] as String? : null;
    return RecurringExpenseTemplate(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      categoryId: row['category_id'] as String,
      categoryName: catName,
      name: row['name'] as String,
      classification: ExpenseClassification.fromDbValue(
        row['classification'] as String?,
      ),
      defaultAmount: _parseExactDecimal(row['default_amount']),
      paymentMethod: PaymentMethod.fromDbValue(row['payment_method'] as String?),
      dayOfMonth: (row['day_of_month'] as num?)?.toInt() ?? 1,
      allocationMode: ExpenseAllocationMode.fromDbValue(
        row['allocation_mode'] as String?,
      ),
      isEstimateDefault: (row['is_estimate_default'] as bool?) ?? true,
      sourceNoteDefault:
          (row['source_note_default'] as String?) ?? 'Perkiraan rutin bulanan',
      notes: row['notes'] as String?,
      isActive: (row['is_active'] as bool?) ?? true,
    );
  }

  @visibleForTesting
  static ExpensePeriodSummary mapSummaryJson(Map<String, dynamic> json) {
    final rawCats =
        (json['by_category'] as List<dynamic>? ?? const <dynamic>[]);
    final byCategory = rawCats.map((entry) {
      final map = Map<String, dynamic>.from(entry as Map);
      return CategoryExpenseBreakdown(
        categoryId: map['category_id'] as String,
        categoryName: map['category_name'] as String,
        classification: ExpenseClassification.fromDbValue(
          map['classification'] as String?,
        ),
        transactionCount: (map['transaction_count'] as num?)?.toInt() ?? 0,
        totalAmount: _parseExactDecimal(map['total_amount']),
        abcAmount: _parseExactDecimal(map['abc_amount']),
        cashAmount: _parseExactDecimal(map['cash_amount']),
      );
    }).toList(growable: false);

    return ExpensePeriodSummary(
      period: DateTime.parse(json['period'] as String),
      previousPeriod: DateTime.parse(json['previous_period'] as String),
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      estimateCount: (json['estimate_count'] as num?)?.toInt() ?? 0,
      totalAll: _parseExactDecimal(json['total_all']),
      totalCash: _parseExactDecimal(json['total_cash']),
      totalNonCash: _parseExactDecimal(json['total_non_cash']),
      directMaterialTotal: _parseExactDecimal(json['direct_material_total']),
      abcLaborTotal: _parseExactDecimal(json['abc_labor_total']),
      abcOverheadTotal: _parseExactDecimal(json['abc_overhead_total']),
      abcEligibleTotal: _parseExactDecimal(json['abc_eligible_total']),
      periodExpenseTotal: _parseExactDecimal(json['period_expense_total']),
      unexpectedExpenseTotal:
          _parseExactDecimal(json['unexpected_expense_total']),
      previousPeriodTotal: _parseExactDecimal(json['previous_period_total']),
      deltaVsPrevious: _parseExactDecimal(json['delta_vs_previous']),
      byCategory: byCategory,
    );
  }

  @visibleForTesting
  static FullCostReconciliation mapFullReconciliationJson(
    Map<String, dynamic> json,
  ) {
    final summaryRaw = Map<String, dynamic>.from(
      json['expense_summary'] as Map,
    );
    return FullCostReconciliation(
      period: DateTime.parse(json['period'] as String),
      expenseSummary: mapSummaryJson(summaryRaw),
      abcEligibleExpenseTotal:
          _parseExactDecimal(json['abc_eligible_expense_total']),
      syncedResourceCostTotal:
          _parseExactDecimal(json['synced_resource_cost_total']),
      manualResourceCostTotal:
          _parseExactDecimal(json['manual_resource_cost_total']),
      syncGap: _parseExactDecimal(json['sync_gap']),
      resourceTotal: _parseExactDecimal(json['resource_total']),
      allocatedTotal: _parseExactDecimal(json['allocated_total']),
      unallocatedTotal: _parseExactDecimal(json['unallocated_total']),
      absorbedTotal: _parseExactDecimal(json['absorbed_total']),
      unusedTotal: _parseExactDecimal(json['unused_total']),
      directMaterialInvoices:
          _parseExactDecimal(json['direct_material_invoices']),
      theoreticalRecipeMaterial:
          _parseExactDecimal(json['theoretical_recipe_material']),
      materialPurchaseVariance:
          _parseExactDecimal(json['material_purchase_variance']),
    );
  }

  static Decimal _parseExactDecimal(Object? raw) {
    if (raw == null) return Decimal.zero;
    return Decimal.parse(raw.toString());
  }
}
