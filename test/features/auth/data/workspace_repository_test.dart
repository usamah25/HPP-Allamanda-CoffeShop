import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

void main() {
  late _MockSupabaseClient mockClient;
  late _MockGoTrueClient mockAuth;
  late SupabaseWorkspaceRepository repository;

  const sbUser = User(
    id: 'uid-123',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-11-29T00:00:00Z',
    email: 'owner@allamanda.id',
  );

  setUp(() {
    mockClient = _MockSupabaseClient();
    mockAuth = _MockGoTrueClient();
    when(() => mockClient.auth).thenReturn(mockAuth);
    repository = SupabaseWorkspaceRepository(mockClient);
  });

  group('SupabaseWorkspaceRepository', () {
    test('listMyWorkspaces returns empty list when unauthenticated', () async {
      when(() => mockAuth.currentUser).thenReturn(null);
      final result = await repository.listMyWorkspaces();
      expect(result, isEmpty);
      verifyNever(() => mockClient.from(any()));
    });

    test('createWorkspace validates blank name before calling RPC', () async {
      when(() => mockAuth.currentUser).thenReturn(sbUser);
      await expectLater(
        repository.createWorkspace(name: '   '),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            'Nama usaha wajib diisi.',
          ),
        ),
      );
      verifyNever(() => mockClient.rpc<String>(any(), params: any(named: 'params')));
    });

    test('createWorkspace rejects unauthenticated caller before calling RPC', () async {
      when(() => mockAuth.currentUser).thenReturn(null);
      await expectLater(
        repository.createWorkspace(name: 'Allamanda Kopi Bintaro'),
        throwsA(isA<AuthFailure>()),
      );
      verifyNever(() => mockClient.rpc<String>(any(), params: any(named: 'params')));
    });

    test('createWorkspace maps PostgrestException from RPC to AppFailure', () async {
      when(() => mockAuth.currentUser).thenReturn(sbUser);
      when(
        () => mockClient.rpc<String>(
          'create_workspace_with_initial_data',
          params: {'p_name': 'Allamanda'},
        ),
      ).thenThrow(
        const PostgrestException(
          message: 'not authenticated',
          code: 'P0001',
        ),
      );

      await expectLater(
        repository.createWorkspace(name: '  Allamanda  '),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('mapMemberRow parses owner/admin and capacity modes accurately', () {
      final ownerWs = SupabaseWorkspaceRepository.mapMemberRow({
        'role': 'owner',
        'workspaces': {
          'id': 'ws-1',
          'name': 'Allamanda Kopi Bintaro',
          'rounding_step': 500,
          'capacity_mode': 'capacity',
          'created_at': '2026-11-29T05:00:00Z',
        },
      });
      expect(ownerWs.id, 'ws-1');
      expect(ownerWs.name, 'Allamanda Kopi Bintaro');
      expect(ownerWs.role, WorkspaceRole.owner);
      expect(ownerWs.roundingStep, 500);
      expect(ownerWs.capacityMode, CapacityMode.capacity);

      final adminWs = SupabaseWorkspaceRepository.mapMemberRow({
        'role': 'admin',
        'workspaces': {
          'id': 'ws-2',
          'name': 'Cabang 2',
          'rounding_step': 100,
          'capacity_mode': 'absorb_all',
          'created_at': '2026-11-29T05:00:00Z',
        },
      });
      expect(adminWs.role, WorkspaceRole.admin);
      expect(adminWs.capacityMode, CapacityMode.absorbAll);
    });

    test('updateCapacityMode rejects unauthenticated caller before calling DB', () async {
      when(() => mockAuth.currentUser).thenReturn(null);
      await expectLater(
        repository.updateCapacityMode(
          workspaceId: 'ws-1',
          capacityMode: CapacityMode.absorbAll,
        ),
        throwsA(isA<AuthFailure>()),
      );
      verifyNever(() => mockClient.from(any()));
    });

    test('updateRoundingStep rejects roundingStep < 1 before calling DB', () async {
      when(() => mockAuth.currentUser).thenReturn(sbUser);
      await expectLater(
        repository.updateRoundingStep(workspaceId: 'ws-1', roundingStep: 0),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            'Langkah pembulatan minimal 1',
          ),
        ),
      );
      verifyNever(() => mockClient.from(any()));
    });

    test('updateRoundingStep rejects unauthenticated caller before calling DB', () async {
      when(() => mockAuth.currentUser).thenReturn(null);
      await expectLater(
        repository.updateRoundingStep(workspaceId: 'ws-1', roundingStep: 500),
        throwsA(isA<AuthFailure>()),
      );
      verifyNever(() => mockClient.from(any()));
    });
  });
}
