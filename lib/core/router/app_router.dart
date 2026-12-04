import 'package:allamanda_hpp/features/abc_inputs/presentation/activity_capacity_screen.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/product_activity_usage_screen.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/production_volumes_screen.dart';
import 'package:allamanda_hpp/features/activities/presentation/activities_screen.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/auth/presentation/create_workspace_screen.dart';
import 'package:allamanda_hpp/features/auth/presentation/login_screen.dart';
import 'package:allamanda_hpp/features/auth/presentation/workspace_gate_screen.dart';
import 'package:allamanda_hpp/features/calculation/presentation/hpp_calculation_screen.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_allocation_screen.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_cost_form_screen.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_costs_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/category_default_allocation_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/copy_previous_month_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/costs_and_expenses_hub_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_categories_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_detail_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_form_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/recurring_expenses_screen.dart';
import 'package:allamanda_hpp/features/history/presentation/calculation_detail_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_categories_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_detail_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_form_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredients_screen.dart';
import 'package:allamanda_hpp/features/pricing/presentation/pricing_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_detail_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_form_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/products_screen.dart';
import 'package:allamanda_hpp/features/readiness/presentation/data_readiness_screen.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_editor_screen.dart';
import 'package:allamanda_hpp/features/reports/presentation/reports_hub_screen.dart';
import 'package:allamanda_hpp/features/shell/presentation/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const String login = '/login';
  static const String workspaceGate = '/workspace-gate';
  static const String workspaceSetup = '/workspace-setup';
  static const String beranda = '/beranda';
  static const String bahan = '/bahan';
  static const String ingredientCategories = '/bahan/kategori';
  static const String ingredientCreate = '/bahan/baru';
  static String ingredientDetail(String id) => '/bahan/$id';
  static String ingredientEdit(String id) => '/bahan/$id/edit';
  static const String resep = '/resep';
  static const String productCreate = '/resep/menu/baru';
  static String productDetail(String id) => '/resep/menu/$id';
  static String productEdit(String id) => '/resep/menu/$id/edit';
  static String productRecipe(String id) => '/resep/menu/$id/resep';
  static const String abc = '/abc';
  static const String expenseCreate = '/abc/pengeluaran/baru';
  static const String expenseCopyPrevious = '/abc/pengeluaran/salin';
  static String expenseDetail(String id) => '/abc/pengeluaran/$id';
  static String expenseEdit(String id) => '/abc/pengeluaran/$id/edit';
  static const String expenseCategories = '/abc/pengeluaran/kategori';
  static String expenseCategoryDefaultAlloc(String id) =>
      '/abc/pengeluaran/kategori/$id/alokasi';
  static const String expenseRecurring = '/abc/pengeluaran/rutin';
  static const String activities = '/abc/aktivitas';
  static const String resourceCosts = '/abc/sumber-daya';
  static const String resourceCostCreate = '/abc/sumber-daya/baru';
  static String resourceCostEdit(String id) => '/abc/sumber-daya/$id/edit';
  static String resourceCostAllocate(String id) => '/abc/sumber-daya/$id/alokasi';
  static const String activityCapacity = '/abc/kapasitas';
  static const String productActivityUsage = '/abc/pemakaian';
  static const String productionVolumes = '/abc/volume';
  static const String laporan = '/laporan';
  static String calculationDetail(String id) => '/laporan/riwayat/$id';

  /// Root-level (outside the tab shell) Hitung HPP screen (US-502).
  static String hppCalculation({String? productId}) => productId == null
      ? '/hitung'
      : '/hitung?productId=${Uri.encodeQueryComponent(productId)}';

  /// Root-level (outside the tab shell) Harga Jual recommendation screen (US-601).
  static String pricing({String? productId}) => productId == null
      ? '/hitung/harga'
      : '/hitung/harga?productId=${Uri.encodeQueryComponent(productId)}';
}

final _routerRefreshProvider = Provider<_RouterRefreshListenable>((ref) {
  final listenable = _RouterRefreshListenable();
  ref.listen(authStateProvider, (_, _) => listenable.notify());
  ref.listen(myWorkspacesProvider, (_, _) => listenable.notify());
  ref.onDispose(listenable.dispose);
  return listenable;
});

class _RouterRefreshListenable extends ChangeNotifier {
  void notify() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(_routerRefreshProvider);
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.beranda,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final authAsync = ref.read(authStateProvider);
      final workspacesAsync = ref.read(myWorkspacesProvider);

      if (authAsync.isLoading) {
        return location == AppRoutes.workspaceGate
            ? null
            : AppRoutes.workspaceGate;
      }

      if (authAsync.hasError) {
        return location == AppRoutes.workspaceGate
            ? null
            : AppRoutes.workspaceGate;
      }

      final user = authAsync.asData?.value;
      if (user == null) {
        return location == AppRoutes.login ? null : AppRoutes.login;
      }

      if (workspacesAsync.isLoading || workspacesAsync.hasError) {
        return location == AppRoutes.workspaceGate
            ? null
            : AppRoutes.workspaceGate;
      }

      final workspaces = workspacesAsync.asData?.value ?? const [];
      if (workspaces.isEmpty) {
        return location == AppRoutes.workspaceSetup
            ? null
            : AppRoutes.workspaceSetup;
      }

      if (location == AppRoutes.login ||
          location == AppRoutes.workspaceGate ||
          location == AppRoutes.workspaceSetup) {
        return AppRoutes.beranda;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.workspaceGate,
        builder: (context, state) => const WorkspaceGateScreen(),
      ),
      GoRoute(
        path: AppRoutes.workspaceSetup,
        builder: (context, state) => const CreateWorkspaceScreen(),
      ),
      GoRoute(
        path: '/hitung',
        builder: (context, state) => HppCalculationScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
      ),
      GoRoute(
        path: '/hitung/harga',
        builder: (context, state) => PricingScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.beranda,
                builder: (context, state) => const DataReadinessScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.bahan,
                builder: (context, state) => const IngredientsScreen(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'kategori',
                    builder: (context, state) =>
                        const IngredientCategoriesScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'baru',
                    builder: (context, state) => const IngredientFormScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: ':id',
                    builder: (context, state) => IngredientDetailScreen(
                      ingredientId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'edit',
                        builder: (context, state) => IngredientFormScreen(
                          ingredientId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.resep,
                builder: (context, state) => const ProductsScreen(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'menu/baru',
                    builder: (context, state) => const ProductFormScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'menu/:id',
                    builder: (context, state) => ProductDetailScreen(
                      productId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'edit',
                        builder: (context, state) => ProductFormScreen(
                          productId: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'resep',
                        builder: (context, state) => RecipeEditorScreen(
                          productId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.abc,
                builder: (context, state) {
                  final tab = state.uri.queryParameters['tab'];
                  final seg = tab == 'produksi'
                      ? CostsHubSegment.production
                      : CostsHubSegment.expenses;
                  return CostsAndExpensesHubScreen(
                    initialSegment: seg,
                    initialCategoryFilter:
                        state.uri.queryParameters['categoryId'],
                  );
                },
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pengeluaran/baru',
                    builder: (context, state) => const ExpenseFormScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pengeluaran/salin',
                    builder: (context, state) =>
                        const CopyPreviousMonthScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pengeluaran/kategori',
                    builder: (context, state) =>
                        const ExpenseCategoriesScreen(),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: ':id/alokasi',
                        builder: (context, state) =>
                            CategoryDefaultAllocationScreen(
                          categoryId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pengeluaran/rutin',
                    builder: (context, state) =>
                        const RecurringExpensesScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pengeluaran/:id',
                    builder: (context, state) => ExpenseDetailScreen(
                      expenseId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'edit',
                        builder: (context, state) => ExpenseFormScreen(
                          expenseId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'aktivitas',
                    builder: (context, state) => const ActivitiesScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'sumber-daya',
                    builder: (context, state) => const ResourceCostsScreen(),
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'baru',
                        builder: (context, state) =>
                            const ResourceCostFormScreen(),
                      ),
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: ':id/edit',
                        builder: (context, state) => ResourceCostFormScreen(
                          costId: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: ':id/alokasi',
                        builder: (context, state) => ResourceAllocationScreen(
                          resourceCostId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'kapasitas',
                    builder: (context, state) => const ActivityCapacityScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'pemakaian',
                    builder: (context, state) =>
                        const ProductActivityUsageScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'volume',
                    builder: (context, state) =>
                        const ProductionVolumesScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.laporan,
                builder: (context, state) => const ReportsHubScreen(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'riwayat/:id',
                    builder: (context, state) => CalculationDetailScreen(
                      calculationId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
