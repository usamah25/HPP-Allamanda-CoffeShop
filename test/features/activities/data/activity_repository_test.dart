import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SupabaseActivityRepository.buildWritePayload', () {
    test('trims name and driverName and serializes cost_class db value', () {
      final payload = SupabaseActivityRepository.buildWritePayload(
        const ActivityInput(
          name: '  Mesin kopi  ',
          costClass: CostClass.overhead,
          driverName: '  shot espresso  ',
        ),
      );

      expect(payload, {
        'name': 'Mesin kopi',
        'cost_class': 'overhead',
        'driver_name': 'shot espresso',
      });
    });

    test('rejects blank activity name or blank cost driver', () {
      expect(
        () => SupabaseActivityRepository.buildWritePayload(
          const ActivityInput(
            name: '   ',
            costClass: CostClass.labor,
            driverName: 'menit barista',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => SupabaseActivityRepository.buildWritePayload(
          const ActivityInput(
            name: 'Pembuatan minuman',
            costClass: CostClass.labor,
            driverName: ' ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseActivityRepository.buildBlockedDeleteFailure (US-402)', () {
    test('returns clear Indonesian guidance listing all active dependencies', () {
      const deps = ActivityDependencyCounts(
        allocationsCount: 2,
        usagesCount: 3,
        capacitiesCount: 1,
      );

      expect(deps.hasDependencies, isTrue);
      final failure = SupabaseActivityRepository.buildBlockedDeleteFailure(deps);

      expect(
        failure.message,
        'Ubah atau hapus alokasi/pemakaian aktivitas ini terlebih dahulu.',
      );
      expect(
        failure.actionHint,
        contains('2 alokasi biaya, 3 pemakaian menu, 1 data kapasitas'),
      );
    });

    test('reports hasDependencies = false when all dependency counts are zero', () {
      const deps = ActivityDependencyCounts(
        allocationsCount: 0,
        usagesCount: 0,
        capacitiesCount: 0,
      );

      expect(deps.hasDependencies, isFalse);
      expect(deps.describeIndonesian(), isEmpty);
    });
  });

  group('SupabaseActivityRepository.mapActivityRow', () {
    test('maps database row accurately to immutable Activity model', () {
      final activity = SupabaseActivityRepository.mapActivityRow({
        'id': 'act-1',
        'workspace_id': 'ws-1',
        'name': 'Pembuatan minuman',
        'cost_class': 'labor',
        'driver_name': 'menit barista',
      });

      expect(activity.id, 'act-1');
      expect(activity.workspaceId, 'ws-1');
      expect(activity.name, 'Pembuatan minuman');
      expect(activity.costClass, CostClass.labor);
      expect(activity.driverName, 'menit barista');
    });
  });
}
