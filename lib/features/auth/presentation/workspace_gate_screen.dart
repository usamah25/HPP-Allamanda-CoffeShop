import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Intermediate gate displayed while session/workspace membership is loading or retrying on error.
///
/// Prevents temporary network errors from being misread as "user has 0 workspaces".
class WorkspaceGateScreen extends ConsumerWidget {
  const WorkspaceGateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authStateProvider);
    final workspacesAsync = ref.watch(myWorkspacesProvider);

    if (authAsync.hasError) {
      final failure = AppErrorMapper.map(authAsync.error!);
      return Scaffold(
        body: SafeArea(
          child: AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () => ref.invalidate(authStateProvider),
          ),
        ),
      );
    }

    if (workspacesAsync.hasError) {
      final failure = AppErrorMapper.map(workspacesAsync.error!);
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppErrorView(
                      message: failure.message,
                      actionHint: failure.actionHint,
                      onRetry: () =>
                          ref.read(myWorkspacesProvider.notifier).reload(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SecondaryButton(
                      label: 'Keluar Akun',
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return const Scaffold(
      body: SafeArea(
        child: AppLoadingView(message: 'Memeriksa sesi dan workspace Anda...'),
      ),
    );
  }
}
