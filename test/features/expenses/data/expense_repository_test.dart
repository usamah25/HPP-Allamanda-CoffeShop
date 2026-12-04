import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/expenses/data/expense_repository.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SupabaseExpenseRepository JSON mappers (exact TEXT numerics)', () {
    test('maps expense_period_summary preserving full Decimal precision', () {
      final summary = SupabaseExpenseRepository.mapSummaryJson({
        'period': '2026-10-01',
        'previous_period': '2026-09-01',
        'transaction_count': 39,
        'estimate_count': 4,
        'total_all': '80651000',
        'total_cash': '79151000',
        'total_non_cash': '1500000',
        'direct_material_total': '53206000',
        'abc_labor_total': '8400000',
        'abc_overhead_total': '10800000',
        'abc_eligible_total': '19200000',
        'period_expense_total': '7695000',
        'unexpected_expense_total': '550000',
        'previous_period_total': '0',
        'delta_vs_previous': '80651000',
        'by_category': [
          {
            'category_id': 'c-1',
            'category_name': 'Pembelian Bahan Baku & Kemasan Resep',
            'classification': 'direct_material',
            'transaction_count': 15,
            'total_amount': '53206000',
            'abc_amount': '0',
            'cash_amount': '53206000',
          },
        ],
      });

      expect(summary.totalAll, Decimal.fromInt(80651000));
      expect(summary.totalCash, Decimal.fromInt(79151000));
      expect(summary.totalNonCash, Decimal.fromInt(1500000));
      expect(summary.abcEligibleTotal, Decimal.fromInt(19200000));
      expect(summary.actualCount, 35);
      expect(summary.byCategory.single.categoryName, contains('Bahan Baku'));
    });

    test('maps full_cost_reconciliation and verifies 3-tier identities', () {
      final recon = SupabaseExpenseRepository.mapFullReconciliationJson({
        'period': '2026-11-01',
        'expense_summary': {
          'period': '2026-11-01',
          'previous_period': '2026-10-01',
          'transaction_count': 40,
          'estimate_count': 5,
          'total_all': '90300500',
          'total_cash': '88800500',
          'total_non_cash': '1500000',
          'direct_material_total': '61190500',
          'abc_labor_total': '8850000',
          'abc_overhead_total': '11420000',
          'abc_eligible_total': '20270000',
          'period_expense_total': '7745000',
          'unexpected_expense_total': '1095000',
          'previous_period_total': '80651000',
          'delta_vs_previous': '9649500',
          'by_category': const <dynamic>[],
        },
        'abc_eligible_expense_total': '20270000',
        'synced_resource_cost_total': '20270000',
        'manual_resource_cost_total': '0',
        'sync_gap': '0',
        'resource_total': '20270000',
        'allocated_total': '20270000',
        'unallocated_total': '0',
        'absorbed_total': '17940006.34',
        'unused_total': '2329993.66',
        'direct_material_invoices': '61190500',
        'theoretical_recipe_material': '60454153',
        'material_purchase_variance': '736347',
      });

      expect(recon.syncIdentityHolds, isTrue);
      expect(recon.resourceIdentityHolds, isTrue);
      expect(recon.poolIdentityHolds, isTrue);
      expect(recon.materialPurchaseVariance, Decimal.fromInt(736347));
      expect(recon.absorbedTotal, Decimal.parse('17940006.34'));
    });

    test('buildTemplatePayload rejects day_of_month outside 1..28', () {
      expect(
        () => SupabaseExpenseRepository.buildTemplatePayload(
          RecurringExpenseInput(
            categoryId: 'c1',
            name: 'Sewa',
            classification: ExpenseClassification.abcOverhead,
            defaultAmount: Decimal.fromInt(4500000),
            paymentMethod: PaymentMethod.bankTransfer,
            dayOfMonth: 31,
            sourceNoteDefault: 'Kontrak',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
