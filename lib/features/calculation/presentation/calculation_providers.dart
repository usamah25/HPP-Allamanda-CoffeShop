import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final calculationRepositoryProvider = Provider<CalculationRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseCalculationRepository(client);
});

/// Request key: product + first day of the period.
typedef HppQuery = ({String productId, DateTime period});

/// Display-only HPP preview from `rpc('hpp_calculate')`; nothing is persisted (US-502).
final hppCalculationProvider =
    FutureProvider.autoDispose.family<HppResult, HppQuery>((ref, query) {
  final repo = ref.watch(calculationRepositoryProvider);
  return repo.calculate(productId: query.productId, period: query.period);
});
