import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final calculationHistoryRepositoryProvider =
    Provider<CalculationHistoryRepository>((ref) {
  return SupabaseCalculationHistoryRepository(ref.watch(supabaseClientProvider));
});

/// Immutable calculation snapshots for the active workspace and selected period.
final periodCalculationsProvider =
    FutureProvider<List<CalculationRecord>>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  if (workspace == null) return const [];
  final period = ref.watch(selectedPeriodProvider);
  return ref.watch(calculationHistoryRepositoryProvider).listCalculations(
        workspaceId: workspace.id,
        period: period,
      );
});

/// Immutable calculation snapshots across all periods for the active workspace
/// (used by history "Semua Periode" view and US-603 monthly HPP trends).
final allCalculationsProvider =
    FutureProvider<List<CalculationRecord>>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  if (workspace == null) return const [];
  return ref.watch(calculationHistoryRepositoryProvider).listCalculations(
        workspaceId: workspace.id,
      );
});

/// Single immutable calculation snapshot by ID (`/laporan/riwayat/:id`).
final calculationDetailProvider =
    FutureProvider.family<CalculationRecord, String>((ref, id) async {
  return ref
      .watch(calculationHistoryRepositoryProvider)
      .getCalculation(id: id);
});
