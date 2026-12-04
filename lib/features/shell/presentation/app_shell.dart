import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/auth/presentation/workspace_switcher_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Five-tab editorial bottom navigation shell (`docs/05-UI-GUIDE.md`).
///
/// Tabs: Beranda, Bahan, Resep, Biaya (Pengeluaran + ABC), Laporan.
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const _tabs = <_TabSpec>[
    _TabSpec(keyName: 'beranda', label: 'Beranda', icon: Icons.home_outlined),
    _TabSpec(keyName: 'bahan', label: 'Bahan', icon: Icons.inventory_2_outlined),
    _TabSpec(keyName: 'resep', label: 'Resep', icon: Icons.menu_book_outlined),
    _TabSpec(keyName: 'abc', label: 'Biaya', icon: Icons.account_balance_wallet_outlined),
    _TabSpec(keyName: 'laporan', label: 'Laporan', icon: Icons.bar_chart_outlined),
  ];

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Anda perlu masuk kembali menggunakan email dan kata sandi untuk '
          'mengakses data workspace ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppColors.muted),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(activeWorkspaceProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: InkWell(
          key: const Key('shell_workspace_switcher_btn'),
          borderRadius: BorderRadius.circular(6),
          onTap: workspace == null
              ? null
              : () => showWorkspaceSwitcherSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        workspace?.name ?? 'Allamanda HPP',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.35,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (workspace?.isDemo == true) ...[
                      const SizedBox(width: 6),
                      StatusBadge.estimate(
                        key: const Key('shell_demo_badge'),
                        label: 'DEMO',
                      ),
                    ],
                    if (workspace != null) ...[
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    ],
                  ],
                ),
                if (workspace != null)
                  Text(
                    'Peran: ${workspace.role.label}',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
              ],
            ),
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          IconButton(
            key: const Key('shell_logout_button'),
            tooltip: 'Keluar akun',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => _confirmSignOut(context, ref),
            icon: const Icon(
              Icons.logout_outlined,
              size: 20,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (workspace?.isDemo == true)
            Container(
              key: const Key('shell_demo_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.warning.withValues(alpha: 0.35),
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 14,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Mode Simulasi Demo — bukan data transaksi nyata Allamanda Kopi.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: const Color(0xFF7A5410),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: _EditorialBottomNavBar(
        tabs: _tabs,
        currentIndex: navigationShell.currentIndex,
        onSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec({
    required this.keyName,
    required this.label,
    required this.icon,
  });

  final String keyName;
  final String label;
  final IconData icon;
}

class _EditorialBottomNavBar extends StatelessWidget {
  const _EditorialBottomNavBar({
    required this.tabs,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<_TabSpec> tabs;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: List.generate(tabs.length, (index) {
            final tab = tabs[index];
            final isActive = index == currentIndex;
            final iconColor = isActive ? AppColors.accent : AppColors.inactive;
            final labelColor = isActive ? AppColors.ink : AppColors.inactive;

            return Expanded(
              child: InkWell(
                key: Key('nav_tab_${tab.keyName}'),
                onTap: () => onSelected(index),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 58),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 6),
                      Container(
                        width: 20,
                        height: 2,
                        decoration: BoxDecoration(
                          color:
                              isActive ? AppColors.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Icon(tab.icon, size: 20, color: iconColor),
                      const SizedBox(height: 3),
                      Text(
                        tab.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                          color: labelColor,
                          fontWeight:
                              isActive ? FontWeight.w500 : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
