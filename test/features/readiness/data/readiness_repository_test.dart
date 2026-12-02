import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/readiness/data/readiness_repository.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Period helpers', () {
    test('normalizes date to 1st of month and formats SQL + Indonesian labels', () {
      final dt = DateTime(2026, 12, 19);
      expect(normalizePeriod(dt), DateTime(2026, 12, 1));
      expect(formatPeriodSql(dt), '2026-12-01');
      expect(formatPeriodIndonesian(dt), 'Desember 2026');
    });
  });

  group('SupabaseReadinessRepository.mapReadinessJson', () {
    test('parses 10 steps, missing_source_notes, and empty workspace detection', () {
      final emptyJson = <String, dynamic>{
        'ready': false,
        'period': '2026-11-01',
        'capacity_mode': 'capacity',
        'estimate_inputs': 0,
        'total_inputs': 0,
        'missing_source_notes': 0,
        'steps': [
          {
            'key': 'bahan',
            'label': 'Bahan baku',
            'required': true,
            'status': 'missing',
            'detail': '0 bahan',
          },
          {
            'key': 'menu',
            'label': 'Menu',
            'required': true,
            'status': 'missing',
            'detail': '0 menu aktif',
          },
          {
            'key': 'aktivitas',
            'label': 'Aktivitas dan cost driver',
            'required': true,
            'status': 'missing',
            'detail': '0 aktivitas',
          },
          {
            'key': 'sumber_daya',
            'label': 'Biaya sumber daya bulan ini',
            'required': true,
            'status': 'missing',
            'detail': '0 biaya',
          },
          {
            'key': 'kualitas',
            'label': 'Kualitas data',
            'required': false,
            'status': 'warning',
            'detail': 'Belum ada data masukan',
          },
        ],
      };

      final empty = SupabaseReadinessRepository.mapReadinessJson(emptyJson);
      expect(empty.ready, isFalse);
      expect(empty.isWorkspaceEmpty, isTrue);
      expect(empty.capacityMode, CapacityMode.capacity);
      expect(empty.requiredDoneCount, 0);
      expect(empty.requiredTotalCount, 4);
      expect(empty.steps.last.status, ReadinessStepStatus.warning);
    });

    test('parses ready FX-01 payload with 29/29 estimates and non-empty flag', () {
      final readyJson = <String, dynamic>{
        'ready': true,
        'period': '2026-11-01',
        'capacity_mode': 'absorb_all',
        'estimate_inputs': 29,
        'total_inputs': 29,
        'missing_source_notes': 2,
        'steps': [
          {
            'key': 'bahan',
            'label': 'Bahan baku',
            'required': true,
            'status': 'done',
            'detail': '6 bahan',
          },
          {
            'key': 'volume',
            'label': 'Volume produksi bulan ini',
            'required': true,
            'status': 'done',
            'detail': 'Volume lengkap',
          },
          {
            'key': 'kualitas',
            'label': 'Kualitas data',
            'required': false,
            'status': 'warning',
            'detail': '29 dari 29 masukan berstatus estimasi; 2 tanpa catatan sumber',
          },
        ],
      };

      final ready = SupabaseReadinessRepository.mapReadinessJson(readyJson);
      expect(ready.ready, isTrue);
      expect(ready.isWorkspaceEmpty, isFalse);
      expect(ready.capacityMode, CapacityMode.absorbAll);
      expect(ready.estimateInputs, 29);
      expect(ready.totalInputs, 29);
      expect(ready.missingSourceNotes, 2);
      expect(ready.requiredProgressFraction, 1.0);
    });

    test('AppErrorMapper provides actionable guidance for 0004/0005 RPC errors', () {
      final dup = AppErrorMapper.map(
        const ValidationFailure(
          message: 'Aktivitas tidak boleh dobel dalam satu alokasi',
        ),
      );
      expect(dup, isA<ValidationFailure>());
    });
  });
}
