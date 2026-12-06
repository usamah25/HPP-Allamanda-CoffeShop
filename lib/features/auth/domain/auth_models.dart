import 'package:flutter/foundation.dart';

/// Immutable domain representation of a signed-in user.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
  });

  final String id;
  final String email;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthUser && id == other.id && email == other.email;

  @override
  int get hashCode => Object.hash(id, email);
}

/// Database enum `public.member_role`.
enum WorkspaceRole {
  owner('owner', 'Pemilik'),
  admin('admin', 'Admin');

  const WorkspaceRole(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static WorkspaceRole fromDbValue(String value) {
    return WorkspaceRole.values.firstWhere(
      (role) => role.dbValue == value,
      orElse: () => WorkspaceRole.admin,
    );
  }
}

/// Database enum `public.capacity_mode`.
enum CapacityMode {
  capacity('capacity', 'Kapasitas Normal'),
  absorbAll('absorb_all', 'Serap Semua Biaya');

  const CapacityMode(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static CapacityMode fromDbValue(String value) {
    return CapacityMode.values.firstWhere(
      (mode) => mode.dbValue == value,
      orElse: () => CapacityMode.capacity,
    );
  }
}

/// Immutable domain representation of a workspace and the current user's role in it.
@immutable
class Workspace {
  const Workspace({
    required this.id,
    required this.name,
    required this.role,
    required this.roundingStep,
    required this.capacityMode,
    required this.createdAt,
    this.isDemo = false,
  });

  final String id;
  final String name;
  final WorkspaceRole role;
  final int roundingStep;
  final CapacityMode capacityMode;
  final DateTime createdAt;
  final bool isDemo;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Workspace &&
          id == other.id &&
          name == other.name &&
          role == other.role &&
          roundingStep == other.roundingStep &&
          capacityMode == other.capacityMode &&
          createdAt == other.createdAt &&
          isDemo == other.isDemo;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        role,
        roundingStep,
        capacityMode,
        createdAt,
        isDemo,
      );
}
