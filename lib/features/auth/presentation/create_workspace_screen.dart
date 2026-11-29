import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// US-202: First-run workspace setup screen calling server RPC `create_workspace`.
class CreateWorkspaceScreen extends ConsumerStatefulWidget {
  const CreateWorkspaceScreen({super.key});

  @override
  ConsumerState<CreateWorkspaceScreen> createState() =>
      _CreateWorkspaceScreenState();
}

class _CreateWorkspaceScreenState extends ConsumerState<CreateWorkspaceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _isSubmitting = false;
  AppFailure? _failure;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _failure = null;
    });

    try {
      await ref
          .read(myWorkspacesProvider.notifier)
          .createWorkspace(name: _nameController.text);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _failure = AppErrorMapper.map(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> _signOut() async {
    await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userEmail = ref.watch(authStateProvider).asData?.value?.email;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LANGKAH AWAL',
                    style: theme.textTheme.bodySmall?.copyWith(
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const AccentTitle(
                    prefix: 'Buat ',
                    accentWord: 'Workspace',
                    suffix: ' Usaha',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Workspace menyimpan seluruh data bahan baku, menu, resep, '
                    'biaya aktivitas, dan riwayat perhitungan HPP Anda secara aman '
                    'serta terpisah. Anda otomatis menjadi Pemilik (owner).',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                  if (userEmail != null && userEmail.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Masuk sebagai: $userEmail',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  BracketCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nama usaha / kedai',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            key: const Key('workspace_name_field'),
                            controller: _nameController,
                            enabled: !_isSubmitting,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              hintText: 'Allamanda Kopi Bintaro',
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'Nama usaha wajib diisi';
                              }
                              if (trimmed.length < 2) {
                                return 'Nama usaha minimal 2 karakter';
                              }
                              return null;
                            },
                          ),
                          if (_failure != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            InlineErrorBanner(
                              message: _failure!.message,
                              actionHint: _failure!.actionHint,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          PrimaryButton(
                            key: const Key('workspace_submit_button'),
                            label: 'Buat Workspace',
                            isLoading: _isSubmitting,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SecondaryButton(
                            key: const Key('workspace_logout_button'),
                            label: 'Keluar Akun',
                            onPressed: _isSubmitting ? null : _signOut,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
