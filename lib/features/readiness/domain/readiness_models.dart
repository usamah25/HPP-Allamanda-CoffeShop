import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:flutter/foundation.dart';

/// Status of each step returned by `public.data_readiness()`.
enum ReadinessStepStatus {
  done('done', 'Selesai'),
  missing('missing', 'Kurang'),
  warning('warning', 'Peringatan');

  const ReadinessStepStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static ReadinessStepStatus fromDbValue(String value) {
    return ReadinessStepStatus.values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () => ReadinessStepStatus.missing,
    );
  }
}

/// One guided data-entry checklist step returned by `data_readiness()`.
@immutable
class ReadinessStep {
  const ReadinessStep({
    required this.key,
    required this.label,
    required this.required,
    required this.status,
    required this.detail,
  });

  final String key;
  final String label;
  final bool required;
  final ReadinessStepStatus status;
  final String detail;
}

/// Complete readiness report returned by `public.data_readiness(workspace, period)`.
@immutable
class DataReadiness {
  const DataReadiness({
    required this.ready,
    required this.period,
    required this.capacityMode,
    required this.steps,
    required this.estimateInputs,
    required this.totalInputs,
    required this.missingSourceNotes,
  });

  final bool ready;
  final DateTime period;
  final CapacityMode capacityMode;
  final List<ReadinessStep> steps;
  final int estimateInputs;
  final int totalInputs;
  final int missingSourceNotes;

  int get requiredTotalCount => steps.where((s) => s.required).length;

  int get requiredDoneCount =>
      steps.where((s) => s.required && s.status == ReadinessStepStatus.done).length;

  /// Visual progress ratio (0..1) for editorial [StatRing], never money.
  double get requiredProgressFraction {
    if (requiredTotalCount == 0) return 0;
    return requiredDoneCount / requiredTotalCount;
  }

  /// True only when the workspace has zero core records so `seed_demo_data` is eligible.
  bool get isWorkspaceEmpty {
    if (totalInputs > 0) return false;
    const coreKeys = {'bahan', 'menu', 'aktivitas', 'sumber_daya'};
    for (final step in steps) {
      if (coreKeys.contains(step.key) &&
          step.status == ReadinessStepStatus.done) {
        return false;
      }
    }
    return true;
  }
}
