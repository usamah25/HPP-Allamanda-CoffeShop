import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExpenseClassification', () {
    test('only abc_labor and abc_overhead are ABC eligible (anti-double-count)', () {
      expect(ExpenseClassification.abcLabor.isAbcEligible, isTrue);
      expect(ExpenseClassification.abcOverhead.isAbcEligible, isTrue);
      expect(ExpenseClassification.directMaterial.isAbcEligible, isFalse);
      expect(ExpenseClassification.periodExpense.isAbcEligible, isFalse);
      expect(ExpenseClassification.unexpectedExpense.isAbcEligible, isFalse);
    });

    test('round-trips dbValue via fromDbValue', () {
      for (final c in ExpenseClassification.values) {
        expect(ExpenseClassification.fromDbValue(c.dbValue), c);
      }
    });
  });

  group('ExpenseAggregator.buildSaveExpensePayload', () {
    test('serializes exact Decimal string and normalizes period to 1st of month', () {
      final payload = ExpenseAggregator.buildSaveExpensePayload(
        workspaceId: 'ws-1',
        input: ExpenseInput(
          categoryId: 'cat-pln',
          name: '  Token Listrik PLN #1  ',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.parse('1180000.50'),
          transactionDate: DateTime(2026, 10, 14),
          period: DateTime(2026, 10, 14),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Struk PLN 14/10',
          allocationMode: ExpenseAllocationMode.individual,
          inlineAllocations: [
            AllocationDraftItem(
              activityId: 'act-1',
              sharePct: Decimal.parse('62.5'),
            ),
            AllocationDraftItem(
              activityId: 'act-2',
              sharePct: Decimal.parse('37.5'),
            ),
          ],
        ),
      );

      expect(payload['name'], 'Token Listrik PLN #1');
      expect(payload['amount'], '1180000.5');
      expect(payload['amount'], isA<String>());
      expect(payload['transaction_date'], '2026-10-14');
      expect(payload['period'], '2026-10-01');
      expect(payload['allocation_mode'], 'individual');
      expect((payload['allocations'] as List).length, 2);
    });

    test('forces category_pool for non-ABC classifications and rejects amount <= 0', () {
      final payload = ExpenseAggregator.buildSaveExpensePayload(
        workspaceId: 'ws-1',
        input: ExpenseInput(
          categoryId: 'cat-mat',
          name: 'Biji Kopi 10kg',
          classification: ExpenseClassification.directMaterial,
          amount: Decimal.fromInt(2800000),
          transactionDate: DateTime(2026, 10, 2),
          period: DateTime(2026, 10, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Nota roastery',
          allocationMode: ExpenseAllocationMode.individual,
        ),
      );
      expect(payload['allocation_mode'], 'category_pool');

      expect(
        () => ExpenseAggregator.buildSaveExpensePayload(
          workspaceId: 'ws-1',
          input: ExpenseInput(
            categoryId: 'cat-mat',
            name: 'Invalid',
            classification: ExpenseClassification.periodExpense,
            amount: Decimal.zero,
            transactionDate: DateTime(2026, 10, 2),
            period: DateTime(2026, 10, 1),
            paymentMethod: PaymentMethod.cash,
            isEstimate: true,
            sourceNote: 'Perkiraan',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('ExpenseAggregator summary & trends', () {
    test('computes exact cash vs non-cash, MoM delta, and chronological trends', () {
      final cats = {
        'c-gaji': const ExpenseCategory(
          id: 'c-gaji',
          workspaceId: 'ws',
          name: 'Gaji Barista',
          defaultClassification: ExpenseClassification.abcLabor,
        ),
        'c-dep': const ExpenseCategory(
          id: 'c-dep',
          workspaceId: 'ws',
          name: 'Penyusutan',
          defaultClassification: ExpenseClassification.abcOverhead,
        ),
        'c-mat': const ExpenseCategory(
          id: 'c-mat',
          workspaceId: 'ws',
          name: 'Bahan Baku',
          defaultClassification: ExpenseClassification.directMaterial,
        ),
      };
      final records = [
        ExpenseRecord(
          id: 'e1',
          workspaceId: 'ws',
          categoryId: 'c-gaji',
          name: 'Gaji Okt',
          classification: ExpenseClassification.abcLabor,
          amount: Decimal.fromInt(8400000),
          transactionDate: DateTime(2026, 10, 28),
          period: DateTime(2026, 10, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Slip',
        ),
        ExpenseRecord(
          id: 'e2',
          workspaceId: 'ws',
          categoryId: 'c-dep',
          name: 'Penyusutan Okt',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.fromInt(1500000),
          transactionDate: DateTime(2026, 10, 31),
          period: DateTime(2026, 10, 1),
          paymentMethod: PaymentMethod.nonCash,
          isEstimate: true,
          sourceNote: 'Jadwal aset',
        ),
        ExpenseRecord(
          id: 'e3',
          workspaceId: 'ws',
          categoryId: 'c-mat',
          name: 'Kopi Nov',
          classification: ExpenseClassification.directMaterial,
          amount: Decimal.fromInt(11900000),
          transactionDate: DateTime(2026, 11, 3),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Nota',
        ),
      ];

      final oct = ExpenseAggregator.summarizePeriod(
        period: DateTime(2026, 10, 1),
        allRecords: records,
        categoriesById: cats,
      );
      expect(oct.totalAll, Decimal.fromInt(9900000));
      expect(oct.totalCash, Decimal.fromInt(8400000));
      expect(oct.totalNonCash, Decimal.fromInt(1500000));
      expect(oct.abcEligibleTotal, Decimal.fromInt(9900000));

      final nov = ExpenseAggregator.summarizePeriod(
        period: DateTime(2026, 11, 1),
        allRecords: records,
        categoriesById: cats,
      );
      expect(nov.previousPeriodTotal, Decimal.fromInt(9900000));
      expect(nov.deltaVsPrevious, Decimal.fromInt(2000000));
      expect(nov.directMaterialTotal, Decimal.fromInt(11900000));
      expect(nov.abcEligibleTotal, Decimal.zero);

      final trends = ExpenseAggregator.buildMonthlyTrends(records);
      expect(trends.length, 2);
      expect(trends.first.period, DateTime(2026, 10, 1));
      expect(trends.last.period, DateTime(2026, 11, 1));
    });
  });
}
