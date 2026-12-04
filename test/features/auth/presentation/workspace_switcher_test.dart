import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/demo_workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/auth/presentation/workspace_switcher_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAuthRepo implements AuthRepository {
  @override
  AuthUser? get currentUser => const AuthUser(id: 'u-1', email: 'owner@allamanda.id');

  @override
  Stream<AuthUser?> authStateChanges() => const Stream.empty();

  @override
  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  }) async =>
      currentUser!;

  @override
  Future<void> signOut() async {}
}

class _StubWsRepo implements WorkspaceRepository {
  _StubWsRepo(this.items);
  final List<Workspace> items;

  @override
  Future<List<Workspace>> listMyWorkspaces() async => List.of(items);

  @override
  Future<Workspace> createWorkspace({required String name}) async {
    final ws = Workspace(
      id: 'ws-new',
      name: name,
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 11, 1),
    );
    items.add(ws);
    return ws;
  }

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async =>
      items.first;

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async =>
      items.first;
}

class _StubDemoRepo implements DemoWorkspaceRepository {
  int createCalls = 0;
  String? deletedId;

  @override
  Future<Workspace> createDemoWorkspaceOctNov2026({
    String name = 'Allamanda Kopi — Demo Okt–Nov 2026',
  }) async {
    createCalls += 1;
    return Workspace(
      id: 'ws-demo-created',
      name: name,
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 11, 1),
      isDemo: true,
    );
  }

  @override
  Future<void> deleteDemoWorkspace({required String workspaceId}) async {
    deletedId = workspaceId;
  }
}

void main() {
  testWidgets('switches workspace, creates demo, and hides delete icon for admin or non-demo', (
    tester,
  ) async {
    final prodWs = Workspace(
      id: 'ws-prod',
      name: 'Allamanda Produksi',
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 10, 1),
      isDemo: false,
    );
    final ownerDemo = Workspace(
      id: 'ws-demo-owner',
      name: 'Demo Owner',
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 10, 2),
      isDemo: true,
    );
    final adminDemo = Workspace(
      id: 'ws-demo-admin',
      name: 'Demo Admin',
      role: WorkspaceRole.admin,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 10, 3),
      isDemo: true,
    );

    final demoRepo = _StubDemoRepo();
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
          workspaceRepositoryProvider.overrideWithValue(
            _StubWsRepo([prodWs, ownerDemo, adminDemo]),
          ),
          demoWorkspaceRepositoryProvider.overrideWithValue(demoRepo),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp(
              theme: AppTheme.light(useGoogleFonts: false),
              home: const Scaffold(body: WorkspaceSwitcherSheet()),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Production workspace has NO delete button; admin demo has NO delete button; owner demo HAS delete button.
    expect(find.byKey(const Key('ws_delete_demo_ws-prod')), findsNothing);
    expect(find.byKey(const Key('ws_delete_demo_ws-demo-admin')), findsNothing);
    expect(find.byKey(const Key('ws_delete_demo_ws-demo-owner')), findsOneWidget);

    // DEMO badges shown only on demo workspaces.
    expect(find.byKey(const Key('ws_demo_badge_ws-prod')), findsNothing);
    expect(find.byKey(const Key('ws_demo_badge_ws-demo-owner')), findsOneWidget);

    // Owner deletes ownerDemo after confirmation dialog.
    await tester.tap(find.byKey(const Key('ws_delete_demo_ws-demo-owner')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ws_delete_demo_confirm_btn')));
    await tester.pumpAndSettle();
    expect(demoRepo.deletedId, 'ws-demo-owner');

    // Creating Demo Okt-Nov 2026 selects it and returns isDemo == true.
    await container
        .read(myWorkspacesProvider.notifier)
        .createDemoWorkspaceOctNov2026();
    expect(demoRepo.createCalls, 1);
    expect(container.read(activeWorkspaceProvider)?.id, 'ws-demo-created');
    expect(container.read(activeWorkspaceProvider)?.isDemo, isTrue);
  });
}
