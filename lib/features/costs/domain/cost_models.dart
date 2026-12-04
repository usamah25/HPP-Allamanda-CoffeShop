import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Immutable Stage-1 allocation line (`public.resource_allocations`, US-403).
@immutable
class ResourceAllocation {
  const ResourceAllocation({
    required this.resourceCostId,
    required this.activityId,
    this.activityName,
    required this.sharePct,
  });

  final String resourceCostId;
  final String activityId;
  final String? activityName;
  final Decimal sharePct;
}

/// Source origin of a `public.resource_costs` row (migration 0007).
enum ResourceCostSource {
  manual('manual', 'Manual'),
  expenseLedger('expense_ledger', 'Dari Pengeluaran');

  const ResourceCostSource(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static ResourceCostSource fromDbValue(String? value) {
    return ResourceCostSource.values.firstWhere(
      (source) => source.dbValue == value,
      orElse: () => ResourceCostSource.manual,
    );
  }
}

/// Immutable monthly resource cost record (`public.resource_costs`, US-403).
@immutable
class ResourceCost {
  const ResourceCost({
    required this.id,
    required this.workspaceId,
    required this.period,
    required this.name,
    required this.amount,
    required this.isEstimate,
    this.sourceNote,
    this.allocations = const [],
    this.sourceType = ResourceCostSource.manual,
    this.expenseCategoryId,
    this.sourceExpenseId,
  });

  final String id;
  final String workspaceId;
  final DateTime period;
  final String name;
  final Decimal amount;
  final bool isEstimate;
  final String? sourceNote;
  final List<ResourceAllocation> allocations;
  final ResourceCostSource sourceType;
  final String? expenseCategoryId;
  final String? sourceExpenseId;

  bool get isFromExpenseLedger => sourceType == ResourceCostSource.expenseLedger;

  Decimal get allocatedPercent =>
      allocations.fold(Decimal.zero, (sum, a) => sum + a.sharePct);

  bool get isAllocated100 =>
      allocations.isNotEmpty && allocatedPercent == Decimal.fromInt(100);
}

/// Validated input for creating or updating a monthly resource cost (US-403).
@immutable
class ResourceCostInput {
  const ResourceCostInput({
    required this.name,
    required this.amount,
    required this.isEstimate,
    required this.sourceNote,
  });

  final String name;
  final Decimal amount;
  final bool isEstimate;
  final String sourceNote;
}

/// Draft row submitted atomically to `public.save_allocations()` (US-403).
@immutable
class AllocationDraftItem {
  const AllocationDraftItem({
    required this.activityId,
    required this.sharePct,
  });

  final String activityId;
  final Decimal sharePct;
}

/// Exact [Decimal] helpers for 100% atomic allocation UI & RPC serialization (no `double`).
abstract final class AllocationMath {
  static final Decimal hundred = Decimal.fromInt(100);

  /// Computes exact remaining percentage for the last allocation row (`100 - sum(preceding)`).
  static Decimal remainingForLastRow(List<Decimal> precedingShares) {
    final sumPreceding = precedingShares.fold(Decimal.zero, (a, b) => a + b);
    return hundred - sumPreceding;
  }

  /// Computes exact sum of all share percentages.
  static Decimal sum(List<Decimal> shares) {
    return shares.fold(Decimal.zero, (a, b) => a + b);
  }

  /// Display-only helper for showing indicative allocated Rupiah per row (not persisted).
  static Decimal indicativeAmount({
    required Decimal resourceAmount,
    required Decimal sharePct,
  }) {
    return ((resourceAmount * sharePct) / hundred)
        .toDecimal(scaleOnInfinitePrecision: 2);
  }

  /// Checks whether [items] satisfy all preconditions for `save_allocations`.
  static bool isValidDraft(List<AllocationDraftItem> items) {
    if (items.isEmpty) return false;
    final seen = <String>{};
    var total = Decimal.zero;
    for (final item in items) {
      if (item.activityId.trim().isEmpty) return false;
      if (!seen.add(item.activityId)) return false;
      if (item.sharePct <= Decimal.zero) return false;
      total += item.sharePct;
    }
    return total == hundred;
  }

  /// Validates [items] and serializes `share_pct` strictly as exact Decimal STRINGS for RPC.
  static List<Map<String, dynamic>> buildRpcItems(
    List<AllocationDraftItem> items,
  ) {
    if (items.isEmpty) {
      throw const ValidationFailure(
        message: 'Total alokasi biaya harus tepat 100 persen (sekarang 0).',
        actionHint: 'Tambahkan minimal satu aktivitas dengan total tepat 100%.',
      );
    }

    final seen = <String>{};
    var total = Decimal.zero;

    for (final item in items) {
      if (item.activityId.trim().isEmpty) {
        throw const ValidationFailure(
          message: 'Setiap baris alokasi wajib memilih aktivitas.',
        );
      }
      if (!seen.add(item.activityId)) {
        throw const ValidationFailure(
          message: 'Aktivitas tidak boleh dobel dalam satu alokasi.',
          actionHint: 'Pilih aktivitas yang berbeda pada setiap baris.',
        );
      }
      if (item.sharePct <= Decimal.zero) {
        throw const ValidationFailure(
          message: 'Persentase setiap baris alokasi harus lebih dari 0%.',
          actionHint: 'Hapus baris yang tidak dipakai atau masukkan nilai > 0%.',
        );
      }
      total += item.sharePct;
    }

    if (total != hundred) {
      throw ValidationFailure(
        message: 'Total alokasi biaya harus tepat 100 persen (sekarang $total).',
        actionHint: 'Sesuaikan persentase hingga total tepat 100%.',
      );
    }

    return items
        .map(
          (item) => <String, dynamic>{
            'activity_id': item.activityId,
            'share_pct': item.sharePct.toString(),
          },
        )
        .toList(growable: false);
  }
}
