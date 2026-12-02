import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/readiness/data/readiness_repository.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';

class StubReadinessRepository implements ReadinessRepository {
  @override
  Future<DataReadiness> getDataReadiness({
    required String workspaceId,
    required DateTime period,
  }) async {
    return DataReadiness(
      ready: false,
      period: period,
      capacityMode: CapacityMode.capacity,
      estimateInputs: 0,
      totalInputs: 0,
      missingSourceNotes: 0,
      steps: const [
        ReadinessStep(
          key: 'bahan',
          label: 'Bahan baku',
          required: true,
          status: ReadinessStepStatus.missing,
          detail: '0 bahan',
        ),
      ],
    );
  }

  @override
  Future<void> seedDemoData({
    required String workspaceId,
    required DateTime period,
  }) async {}
}
