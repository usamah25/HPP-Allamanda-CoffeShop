import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Root widget for Allamanda HPP.
class AllamandaApp extends ConsumerWidget {
  const AllamandaApp({
    super.key,
    this.useGoogleFonts = true,
  });

  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Allamanda HPP',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useGoogleFonts: useGoogleFonts),
      routerConfig: router,
    );
  }
}

/// Fail-loudly screen rendered if `--dart-define` Supabase configuration is missing.
class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({
    super.key,
    required this.message,
    this.useGoogleFonts = true,
  });

  final String message;
  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Allamanda HPP',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useGoogleFonts: useGoogleFonts),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AccentTitle(
                  prefix: 'Konfigurasi ',
                  accentWord: 'Belum Lengkap',
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: AppErrorView(
                    message: message,
                    actionHint:
                        'Jalankan dengan --dart-define=SUPABASE_URL=... '
                        'dan --dart-define=SUPABASE_ANON_KEY=...',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
