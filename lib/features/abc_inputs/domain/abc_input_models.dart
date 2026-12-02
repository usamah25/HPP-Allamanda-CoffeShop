import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Monthly driver capacity record (`public.activity_capacity`, US-404).
@immutable
class ActivityCapacityEntry {
  const ActivityCapacityEntry({
    required this.workspaceId,
    required this.activityId,
    required this.period,
    required this.capacityQty,
    required this.isEstimate,
    this.sourceNote,
  });

  final String workspaceId;
  final String activityId;
  final DateTime period;
  final Decimal capacityQty;
  final bool isEstimate;
  final String? sourceNote;
}

/// Validated input for upserting monthly activity capacity (US-404).
@immutable
class ActivityCapacityInput {
  const ActivityCapacityInput({
    required this.activityId,
    required this.capacityQty,
    required this.isEstimate,
    required this.sourceNote,
  });

  final String activityId;
  final Decimal capacityQty;
  final bool isEstimate;
  final String sourceNote;
}

/// Driver consumption per batch of a product (`public.product_activity_usage`, US-404).
@immutable
class ProductActivityUsageEntry {
  const ProductActivityUsageEntry({
    required this.workspaceId,
    required this.productId,
    required this.activityId,
    required this.driverQtyPerBatch,
    required this.isEstimate,
    this.sourceNote,
  });

  final String workspaceId;
  final String productId;
  final String activityId;
  final Decimal driverQtyPerBatch;
  final bool isEstimate;
  final String? sourceNote;
}

/// Validated input for upserting product activity usage (US-404).
@immutable
class ProductActivityUsageInput {
  const ProductActivityUsageInput({
    required this.productId,
    required this.activityId,
    required this.driverQtyPerBatch,
    required this.isEstimate,
    required this.sourceNote,
  });

  final String productId;
  final String activityId;
  final Decimal driverQtyPerBatch;
  final bool isEstimate;
  final String sourceNote;
}

/// Monthly production volume per product (`public.production_volumes`, US-405).
@immutable
class ProductionVolumeEntry {
  const ProductionVolumeEntry({
    required this.workspaceId,
    required this.productId,
    required this.period,
    required this.unitsProduced,
    required this.isEstimate,
    this.sourceNote,
  });

  final String workspaceId;
  final String productId;
  final DateTime period;
  final Decimal unitsProduced;
  final bool isEstimate;
  final String? sourceNote;
}

/// Validated input for upserting monthly production volume (US-405).
@immutable
class ProductionVolumeInput {
  const ProductionVolumeInput({
    required this.productId,
    required this.unitsProduced,
    required this.isEstimate,
    required this.sourceNote,
  });

  final String productId;
  final Decimal unitsProduced;
  final bool isEstimate;
  final String sourceNote;
}
