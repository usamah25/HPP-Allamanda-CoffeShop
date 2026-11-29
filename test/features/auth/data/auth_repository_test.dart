import 'dart:async';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

void main() {
  late _MockGoTrueClient mockAuth;
  late SupabaseAuthRepository repository;

  const sbUser = sb.User(
    id: 'uid-123',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-11-29T00:00:00Z',
    email: 'owner@allamanda.id',
  );

  setUp(() {
    mockAuth = _MockGoTrueClient();
    repository = SupabaseAuthRepository(mockAuth);
  });

  group('SupabaseAuthRepository', () {
    test('maps currentUser cleanly when signed in or null', () {
      when(() => mockAuth.currentUser).thenReturn(null);
      expect(repository.currentUser, isNull);

      when(() => mockAuth.currentUser).thenReturn(sbUser);
      expect(
        repository.currentUser,
        const AuthUser(id: 'uid-123', email: 'owner@allamanda.id'),
      );
    });

    test('validates empty email or password before calling Supabase', () async {
      await expectLater(
        repository.signInWithPassword(email: '   ', password: 'secret'),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repository.signInWithPassword(email: 'a@b.com', password: ''),
        throwsA(isA<ValidationFailure>()),
      );
      verifyNever(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('trims email and maps AuthResponse user on successful login', () async {
      when(
        () => mockAuth.signInWithPassword(
          email: 'owner@allamanda.id',
          password: 'password123',
        ),
      ).thenAnswer((_) async => sb.AuthResponse(user: sbUser));

      final user = await repository.signInWithPassword(
        email: '  owner@allamanda.id  ',
        password: 'password123',
      );
      expect(user, const AuthUser(id: 'uid-123', email: 'owner@allamanda.id'));
    });

    test('maps Supabase AuthException to Indonesian AuthFailure', () async {
      when(
        () => mockAuth.signInWithPassword(
          email: 'owner@allamanda.id',
          password: 'wrong',
        ),
      ).thenThrow(
        const sb.AuthApiException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
      );

      await expectLater(
        repository.signInWithPassword(
          email: 'owner@allamanda.id',
          password: 'wrong',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.message,
            'message',
            'Email atau kata sandi salah.',
          ),
        ),
      );
    });

    test('streams mapped AuthUser from onAuthStateChange', () async {
      final controller = StreamController<sb.AuthState>();
      addTearDown(controller.close);
      when(() => mockAuth.onAuthStateChange).thenAnswer((_) => controller.stream);

      final emitted = <AuthUser?>[];
      final sub = repository.authStateChanges().listen(emitted.add);
      addTearDown(sub.cancel);

      final session = sb.Session(
        accessToken: 'tok',
        tokenType: 'bearer',
        user: sbUser,
      );
      controller.add(sb.AuthState(sb.AuthChangeEvent.signedIn, session));
      controller.add(const sb.AuthState(sb.AuthChangeEvent.signedOut, null));

      await Future<void>.delayed(Duration.zero);
      expect(emitted, [
        const AuthUser(id: 'uid-123', email: 'owner@allamanda.id'),
        null,
      ]);
    });

    test('delegates signOut and maps network errors cleanly', () async {
      when(() => mockAuth.signOut()).thenAnswer((_) async {});
      await repository.signOut();
      verify(() => mockAuth.signOut()).called(1);

      when(() => mockAuth.signOut()).thenThrow(sb.AuthRetryableFetchException());
      await expectLater(repository.signOut(), throwsA(isA<NetworkFailure>()));
    });
  });
}
