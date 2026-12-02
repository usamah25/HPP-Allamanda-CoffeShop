import 'package:flutter/foundation.dart';

/// Database enum `public.cost_class`.
enum CostClass {
  labor('labor', 'Tenaga Kerja'),
  overhead('overhead', 'Overhead');

  const CostClass(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static CostClass fromDbValue(String value) {
    return CostClass.values.firstWhere(
      (c) => c.dbValue == value,
      orElse: () => CostClass.overhead,
    );
  }
}

/// Immutable ABC activity record (`public.activities`, US-402).
@immutable
class Activity {
  const Activity({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.costClass,
    required this.driverName,
  });

  final String id;
  final String workspaceId;
  final String name;
  final CostClass costClass;
  final String driverName;

  @override
  bool operator ==(Object other) =>
      other is Activity &&
      other.id == id &&
      other.workspaceId == workspaceId &&
      other.name == name &&
      other.costClass == costClass &&
      other.driverName == driverName;

  @override
  int get hashCode => Object.hash(id, workspaceId, name, costClass, driverName);
}

/// Validated input for creating or updating an activity (US-402).
@immutable
class ActivityInput {
  const ActivityInput({
    required this.name,
    required this.costClass,
    required this.driverName,
  });

  final String name;
  final CostClass costClass;
  final String driverName;
}

/// Dependency counts used to block silent cascade deletion of an activity (US-402).
@immutable
class ActivityDependencyCounts {
  const ActivityDependencyCounts({
    required this.allocationsCount,
    required this.usagesCount,
    required this.capacitiesCount,
  });

  final int allocationsCount;
  final int usagesCount;
  final int capacitiesCount;

  bool get hasDependencies =>
      allocationsCount > 0 || usagesCount > 0 || capacitiesCount > 0;

  String describeIndonesian() {
    final parts = <String>[];
    if (allocationsCount > 0) parts.add('$allocationsCount alokasi biaya');
    if (usagesCount > 0) parts.add('$usagesCount pemakaian menu');
    if (capacitiesCount > 0) parts.add('$capacitiesCount data kapasitas');
    return parts.join(', ');
  }
}
