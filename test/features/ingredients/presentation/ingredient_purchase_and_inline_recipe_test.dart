import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_purchase_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/record_purchase_sheet.dart';
import 'package:allamanda_hpp/features/products/presentation/inline_recipe_section.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePurchaseRepo implements IngredientPurchaseRepository {
  final List<IngredientPurchaseRecord> rows = [];
  int _seq = 1;

  @override
  Future<void> deletePurchase({required String id}) async {
    rows.removeWhere((r) => r.id == id);
  }

  @override
  Future<IngredientPurchaseSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  }) async {
    final norm = normalizePeriod(period);
    final match = rows.where((r) => normalizePeriod(r.period) == norm).toList();
    final total = match.fold<Decimal>(Decimal.zero, (s, r) => s + r.totalPrice);
    final distinct = match.map((r) => r.ingredientId).toSet().length;
    return IngredientPurchaseSummary(
      period: norm,
      totalSpent: total,
      purchaseCount: match.length,
      distinctIngredients: distinct,
    );
  }

  @override
  Future<List<IngredientPurchaseRecord>> listForIngredient({
    required String ingredientId,
  }) async =>
      rows.where((r) => r.ingredientId == ingredientId).toList(growable: false);

  @override
  Future<List<IngredientPurchaseRecord>> listForPeriod({
    required String workspaceId,
    required DateTime period,
  }) async {
    final norm = normalizePeriod(period);
    return rows
        .where((r) => normalizePeriod(r.period) == norm)
        .toList(growable: false);
  }

  @override
  Future<String> recordPurchase({
    required String workspaceId,
    required IngredientPurchaseInput input,
  }) async {
    final conv = UnitConverter.toBaseUnit(
      quantity: input.qtyInput,
      fromUnit: input.unitInput,
    );
    final id = 'pur-${_seq++}';
    rows.add(
      IngredientPurchaseRecord(
        id: id,
        workspaceId: workspaceId,
        ingredientId: input.ingredientId,
        ingredientName: 'Susu Fresh Milk',
        baseUnit: conv.baseUnit,
        purchasedAt: input.purchasedAt,
        period: normalizePeriod(input.purchasedAt),
        qtyInput: input.qtyInput,
        unitInput: input.unitInput.symbol,
        qtyBase: conv.quantityBase,
        totalPrice: input.totalPrice,
        isEstimate: input.isEstimate,
        sourceNote: input.sourceNote,
        createdAt: DateTime.now(),
      ),
    );
    return id;
  }
}

class _FixedPeriod extends SelectedPeriodController {
  _FixedPeriod(this._p);
  final DateTime _p;
  @override
  DateTime build() => _p;
}

void main() {
  final sampleWs = Workspace(
    id: 'ws-1',
    name: 'Allamanda Kopi Bintaro',
    role: WorkspaceRole.owner,
    roundingStep: 500,
    capacityMode: CapacityMode.capacity,
    createdAt: DateTime(2026, 10, 1),
  );

  final sampleMilk = Ingredient(
    id: 'ing-susu',
    workspaceId: 'ws-1',
    name: 'Susu Fresh Milk',
    categoryName: 'Susu & Krimer',
    baseUnit: BaseUnit.ml,
    purchasePrice: Decimal.fromInt(22000),
    purchaseQtyBase: Decimal.fromInt(1000),
    purchaseQtyInput: Decimal.one,
    purchaseUnitInput: 'L',
    purchasedAt: DateTime(2026, 11, 2),
    wastePct: Decimal.zero,
    isArchived: false,
    isEstimate: true,
    createdAt: DateTime(2026, 10, 1),
  );

  final sampleCoffee = Ingredient(
    id: 'ing-kopi',
    workspaceId: 'ws-1',
    name: 'Biji Kopi Espresso',
    categoryName: 'Kopi & Teh',
    baseUnit: BaseUnit.g,
    purchasePrice: Decimal.fromInt(300000),
    purchaseQtyBase: Decimal.fromInt(1000),
    purchaseQtyInput: Decimal.one,
    purchaseUnitInput: 'kg',
    purchasedAt: DateTime(2026, 11, 2),
    wastePct: Decimal.zero,
    isArchived: false,
    isEstimate: false,
    createdAt: DateTime(2026, 10, 1),
  );

  testWidgets('Record purchase sheet computes live Decimal unit cost and logs repeat purchase', (
    tester,
  ) async {
    final repo = _FakePurchaseRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(sampleWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriod(DateTime(2026, 11, 1)),
          ),
          ingredientPurchaseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showRecordIngredientPurchaseSheet(
                  ctx,
                  ingredients: [sampleMilk, sampleCoffee],
                  initialIngredient: sampleMilk,
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('purchase_qty_field')), '10');
    await tester.enterText(
      find.byKey(const Key('purchase_total_price_field')),
      '250000',
    );
    await tester.enterText(
      find.byKey(const Key('purchase_note_field')),
      'Agen Susu Bintaro',
    );
    await tester.pumpAndSettle();

    // 250.000 / 10.000 ml = Rp25 / ml (up +Rp3/ml from Rp22/ml)
    expect(find.textContaining('Rp25 / ml'), findsOneWidget);
    expect(find.textContaining('Naik +Rp3/ml'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('purchase_submit_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('purchase_submit_button')));
    await tester.pumpAndSettle();

    expect(repo.rows.length, 1);
    expect(repo.rows.first.totalPrice, Decimal.fromInt(250000));
    expect(repo.rows.first.qtyBase, Decimal.fromInt(10000));
  });

  testWidgets('InlineRecipeSection adds coffee & milk with exact Decimal material preview', (
    tester,
  ) async {
    final lines = <DraftRecipeIngredient>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(useGoogleFonts: false),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: InlineRecipeSection(
                lines: lines,
                allIngredients: [sampleCoffee, sampleMilk],
                yieldQty: Decimal.one,
                yieldLabel: 'gelas',
                enabled: true,
                onAddLine: (line) => setState(() => lines.add(line)),
                onEditLine: (i, u) => setState(() => lines[i] = u),
                onRemoveLine: (i) => setState(() => lines.removeAt(i)),
              ),
            ),
          ),
        ),
      ),
    );

    // Add 18 g coffee (18 * 300 = Rp5.400)
    await tester.tap(find.byKey(const Key('product_inline_recipe_add_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('inline_recipe_qty_field')),
      '18',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inline_recipe_save_btn')));
    await tester.pumpAndSettle();

    expect(lines.length, 1);
    expect(find.text('Biji Kopi Espresso'), findsOneWidget);
    expect(find.byKey(const Key('inline_recipe_preview_total')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('inline_recipe_preview_total')))
          .data,
      'Rp5.400',
    );

    // Add 100 ml milk (100 * 22 = Rp2.200) -> total Rp7.600
    await tester.tap(find.byKey(const Key('product_inline_recipe_add_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('inline_recipe_qty_field')),
      '100',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inline_recipe_save_btn')));
    await tester.pumpAndSettle();

    expect(lines.length, 2);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('inline_recipe_preview_total')))
          .data,
      'Rp7.600',
    );
  });
}
