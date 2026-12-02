import 'dart:async';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/costs/data/cost_repository.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _FakePostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T> {
  _FakePostgrestFilterBuilder(this._future);

  final Future<T> _future;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return _future.then(onValue, onError: onError);
  }
}

void main() {
  group('SupabaseCostRepository.buildWritePayload (D-19)', () {
    test('serializes amount as exact Decimal string and requires source_note even for Estimasi', () {
      final payload = SupabaseCostRepository.buildWritePayload(
        ResourceCostInput(
          name: '  Listrik  ',
          amount: Decimal.parse('1500000'),
          isEstimate: true,
          sourceNote: '  Tagihan  ',
        ),
      );

      expect(payload, {
        'name': 'Listrik',
        'amount': '1500000',
        'is_estimate': true,
        'source_note': 'Tagihan',
      });
      expect(payload['amount'], isA<String>());
    });

    test('rejects empty source_note for both Estimasi and Aktual (D-19)', () {
      expect(
        () => SupabaseCostRepository.buildWritePayload(
          ResourceCostInput(
            name: 'Listrik',
            amount: Decimal.parse('1500000'),
            isEstimate: true,
            sourceNote: '   ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseCostRepository.buildWritePayload(
          ResourceCostInput(
            name: 'Listrik',
            amount: Decimal.parse('1500000'),
            isEstimate: false,
            sourceNote: '',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('rejects blank name and negative amount', () {
      expect(
        () => SupabaseCostRepository.buildWritePayload(
          ResourceCostInput(
            name: '',
            amount: Decimal.parse('1000'),
            isEstimate: true,
            sourceNote: 'Perkiraan awal',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseCostRepository.buildWritePayload(
          ResourceCostInput(
            name: 'Listrik',
            amount: Decimal.parse('-1'),
            isEstimate: true,
            sourceNote: 'Perkiraan awal',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('AllocationMath (exact Decimal, no double)', () {
    test('computes exact remaining percentage for last row without float drift', () {
      final remaining = AllocationMath.remainingForLastRow([
        Decimal.parse('33.33'),
        Decimal.parse('33.33'),
      ]);
      expect(remaining, Decimal.parse('33.34'));
    });

    test('buildRpcItems serializes share_pct strictly as exact Decimal STRING', () {
      final rpcItems = AllocationMath.buildRpcItems([
        AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('33.33')),
        AllocationDraftItem(activityId: 'act-2', sharePct: Decimal.parse('33.33')),
        AllocationDraftItem(activityId: 'act-3', sharePct: Decimal.parse('33.34')),
      ]);

      expect(rpcItems, [
        {'activity_id': 'act-1', 'share_pct': '33.33'},
        {'activity_id': 'act-2', 'share_pct': '33.33'},
        {'activity_id': 'act-3', 'share_pct': '33.34'},
      ]);
      for (final row in rpcItems) {
        expect(row['share_pct'], isA<String>());
      }
    });

    test('rejects duplicate activity_id, total != 100, and share <= 0', () {
      expect(
        () => AllocationMath.buildRpcItems([
          AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('50')),
          AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('50')),
        ]),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Aktivitas tidak boleh dobel dalam satu alokasi'),
          ),
        ),
      );

      expect(
        () => AllocationMath.buildRpcItems([
          AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('80')),
          AllocationDraftItem(activityId: 'act-2', sharePct: Decimal.parse('10')),
        ]),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('harus tepat 100 persen'),
          ),
        ),
      );

      expect(
        () => AllocationMath.buildRpcItems([
          AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('100')),
          AllocationDraftItem(activityId: 'act-2', sharePct: Decimal.zero),
        ]),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseCostRepository.saveAllocations (HARD RULE: RPC only)', () {
    test('invokes rpc(save_allocations) with exact string shares and never touches from()', () async {
      final client = _MockSupabaseClient();
      when(
        () => client.rpc<void>(
          'save_allocations',
          params: any(named: 'params'),
        ),
      ).thenAnswer((_) => _FakePostgrestFilterBuilder<void>(Future.value()));

      final repo = SupabaseCostRepository(client);
      await repo.saveAllocations(
        resourceCostId: 'rc-1',
        items: [
          AllocationDraftItem(activityId: 'act-1', sharePct: Decimal.parse('80')),
          AllocationDraftItem(activityId: 'act-2', sharePct: Decimal.parse('20')),
        ],
      );

      verify(
        () => client.rpc<void>(
          'save_allocations',
          params: {
            'p_resource_cost': 'rc-1',
            'p_items': [
              {'activity_id': 'act-1', 'share_pct': '80'},
              {'activity_id': 'act-2', 'share_pct': '20'},
            ],
          },
        ),
      ).called(1);
      verifyNever(() => client.from(any()));
    });
  });
}
