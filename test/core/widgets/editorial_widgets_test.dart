import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/stat_ring.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(useGoogleFonts: false),
      home: Scaffold(body: child),
    );
  }

  testWidgets('PrimaryButton and SecondaryButton meet >= 44px touch target', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            PrimaryButton(label: 'Simpan', onPressed: () => tapped++),
            SecondaryButton(label: 'Batal', onPressed: () => tapped += 10),
          ],
        ),
      ),
    );

    final primarySize = tester.getSize(find.widgetWithText(ElevatedButton, 'Simpan'));
    final secondarySize = tester.getSize(find.widgetWithText(OutlinedButton, 'Batal'));
    expect(primarySize.height, greaterThanOrEqualTo(44));
    expect(secondarySize.height, greaterThanOrEqualTo(44));

    await tester.tap(find.text('Simpan'));
    await tester.tap(find.text('Batal'));
    expect(tapped, 11);
  });

  testWidgets('BracketCard, StatRing, AccentTitle, and state views render cleanly', (
    tester,
  ) async {
    var retried = false;

    await tester.pumpWidget(
      wrap(
        ListView(
          key: const Key('editorial_list'),
          children: [
            const AccentTitle(prefix: 'Laporan ', accentWord: 'HPP'),
            const BracketCard(child: Text('Konten penting')),
            const StatRing(
              valueText: 'Rp12.405',
              label: 'HPP Es Kopi',
              progress: 0.72,
            ),
            const AppLoadingView(message: 'Menghitung...'),
            const AppEmptyView(
              icon: Icons.inventory_2_outlined,
              title: 'Belum ada bahan',
              description: 'Tambahkan bahan pertama Anda.',
            ),
            AppErrorView(
              message: 'Resep minimal 1 bahan baku',
              actionHint: 'Buka tab Resep untuk menambahkan bahan.',
              onRetry: () => retried = true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('Konten penting'), findsOneWidget);
    expect(find.text('Rp12.405'), findsOneWidget);
    expect(find.text('HPP Es Kopi'), findsOneWidget);
    expect(find.text('Menghitung...'), findsOneWidget);
    expect(find.text('Belum ada bahan'), findsOneWidget);
    expect(find.text('Resep minimal 1 bahan baku'), findsOneWidget);

    await tester.drag(find.byKey(const Key('editorial_list')), const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Coba lagi'));
    expect(retried, isTrue);
  });

  test('AppTheme uses final editorial color palette', () {
    final theme = AppTheme.light(useGoogleFonts: false);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.primary, AppColors.ink);
    expect(theme.colorScheme.secondary, AppColors.accent);
  });
}
