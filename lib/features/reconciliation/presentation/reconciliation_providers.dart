import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final reconciliationRepositoryProvider = Provider<ReconciliationRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseReconciliationRepository(client);
});

/// Display-only reconciliation report for the active workspace & selected period (US-503).
final periodReconciliationProvider =
    FutureProvider.autoDispose<PeriodReconciliation>((ref) {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) {
    throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
  }
  final repo = ref.watch(reconciliationRepositoryProvider);
  return repo.getReconciliation(workspaceId: workspace.id, period: period);
});
