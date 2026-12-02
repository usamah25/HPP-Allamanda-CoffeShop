import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/auth/presentation/create_workspace_screen.dart';
import 'package:allamanda_hpp/features/auth/presentation/login_screen.dart';
import 'package:allamanda_hpp/features/auth/presentation/workspace_gate_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_categories_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_detail_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_form_screen.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredients_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_detail_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/product_form_screen.dart';
import 'package:allamanda_hpp/features/products/presentation/products_screen.dart';
import 'package:allamanda_hpp/features/readiness/presentation/data_readiness_screen.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_editor_screen.dart';
import 'package:allamanda_hpp/features/shell/presentation/app_shell.dart';
import 'package:allamanda_hpp/features/shell/presentation/tab_placeholder_screen.dart';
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
  static const String laporan = '/laporan';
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

  final router = GoRouter(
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
                    path: 'kategori',
                    builder: (context, state) =>
                        const IngredientCategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'baru',
                    builder: (context, state) => const IngredientFormScreen(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) => IngredientDetailScreen(
                      ingredientId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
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
                    path: 'menu/baru',
                    builder: (context, state) => const ProductFormScreen(),
                  ),
                  GoRoute(
                    path: 'menu/:id',
                    builder: (context, state) => ProductDetailScreen(
                      productId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) => ProductFormScreen(
                          productId: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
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
                builder: (context, state) => const TabPlaceholderScreen(
                  titlePrefix: 'Biaya ',
                  titleAccent: 'ABC',
                  icon: Icons.tune_outlined,
                  emptyTitle: 'Modul Aktivitas & Alokasi Biaya',
                  description:
                      'Input biaya sumber daya bulanan, alokasi tepat 100%, '
                      'kapasitas driver, dan volume produksi akan hadir di FASE 4.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.laporan,
                builder: (context, state) => const TabPlaceholderScreen(
                  titlePrefix: 'Laporan ',
                  titleAccent: 'HPP',
                  icon: Icons.bar_chart_outlined,
                  emptyTitle: 'Modul Riwayat & Rekonsiliasi',
                  description:
                      'Rekonsiliasi kapasitas, riwayat perhitungan immutable, '
                      'dan ekspor laporan akan hadir di FASE 5–6.',
                ),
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
