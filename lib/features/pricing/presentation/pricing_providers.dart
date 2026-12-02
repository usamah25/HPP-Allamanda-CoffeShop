import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/pricing/data/pricing_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final pricingRepositoryProvider = Provider<PricingRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabasePricingRepository(client);
});
