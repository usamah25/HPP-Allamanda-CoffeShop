import 'dart:async';
import 'dart:io';

import 'package:allamanda_hpp/core/config/app_config.dart';
import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AppConfig.validate', () {
    test('fails loudly when SUPABASE_URL is empty or invalid', () {
      const emptyUrl = AppConfig(supabaseUrl: '', supabaseAnonKey: 'anon-key');
      expect(emptyUrl.isValid, isFalse);
      expect(emptyUrl.validate, throwsA(isA<AppConfigurationException>()));

      const badUrl = AppConfig(
        supabaseUrl: 'not-a-url',
        supabaseAnonKey: 'anon-key',
      );
      expect(badUrl.validate, throwsA(isA<AppConfigurationException>()));
    });

    test('fails loudly when SUPABASE_ANON_KEY is empty', () {
      const missingKey = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: '   ',
      );
      expect(missingKey.isValid, isFalse);
      expect(missingKey.validate, throwsA(isA<AppConfigurationException>()));
    });

    test('passes when valid URL and anon key are supplied', () {
      const valid = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_publishable_test_key',
      );
      expect(valid.isValid, isTrue);
      expect(valid.validate, returnsNormally);
    });
  });

  group('AppErrorMapper.map', () {
    test('maps invalid login credentials to Indonesian AuthFailure', () {
      final failure = AppErrorMapper.map(
        const AuthApiException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
      );
      expect(failure, isA<AuthFailure>());
      expect(failure.message, 'Email atau kata sandi salah.');
    });

    test('maps network exceptions to NetworkFailure', () {
      expect(
        AppErrorMapper.map(const SocketException('Failed host lookup')),
        isA<NetworkFailure>(),
      );
      expect(
        AppErrorMapper.map(TimeoutException('timeout')),
        isA<NetworkFailure>(),
      );
      expect(
        AppErrorMapper.map(AuthRetryableFetchException()),
        isA<NetworkFailure>(),
      );
    });

    test('preserves database ABC validation messages verbatim with guidance', () {
      final missingRecipe = AppErrorMapper.map(
        const PostgrestException(
          message: 'Resep minimal 1 bahan baku',
          code: 'P0001',
        ),
      );
      expect(missingRecipe, isA<ValidationFailure>());
      expect(missingRecipe.message, 'Resep minimal 1 bahan baku');
      expect(missingRecipe.actionHint, contains('Resep'));

      final unallocated = AppErrorMapper.map(
        const PostgrestException(
          message:
              'Ada biaya sumber daya periode 2026-11-01 yang belum dialokasikan ke aktivitas',
          code: 'P0001',
        ),
      );
      expect(unallocated, isA<ValidationFailure>());
      expect(unallocated.message, contains('belum dialokasikan'));
      expect(unallocated.actionHint, contains('ABC'));
    });

    test('maps RLS 42501 and actual source_note 23514 constraints cleanly', () {
      final rls = AppErrorMapper.map(
        const PostgrestException(
          message: 'new row violates row-level security policy',
          code: '42501',
        ),
      );
      expect(rls, isA<PermissionFailure>());

      final actualProof = AppErrorMapper.map(
        const PostgrestException(
          message:
              'new row for relation "ingredients" violates check constraint "ingredients_actual_requires_source_note"',
          code: '23514',
        ),
      );
      expect(actualProof, isA<ValidationFailure>());
      expect(actualProof.message, contains('Aktual'));
      expect(actualProof.message, contains('bukti/sumber'));
    });

    test('maps FK restrict 23503, base_unit lock, and StorageException cleanly', () {
      final usedInRecipe = AppErrorMapper.map(
        const PostgrestException(
          message:
              'update or delete on table "ingredients" violates foreign key constraint "recipe_items_workspace_id_ingredient_id_fkey"',
          code: '23503',
        ),
      );
      expect(usedInRecipe, isA<ValidationFailure>());
      expect(usedInRecipe.message, contains('resep'));

      final hasPriceHistory = AppErrorMapper.map(
        const PostgrestException(
          message:
              'update or delete on table "ingredients" violates foreign key constraint "ingredient_price_history_workspace_ingredient_fkey"',
          code: '23503',
        ),
      );
      expect(hasPriceHistory, isA<ValidationFailure>());
      expect(hasPriceHistory.message, contains('riwayat harga'));

      final lockedUnit = AppErrorMapper.map(
        const PostgrestException(
          message:
              'Satuan dasar bahan tidak dapat diubah karena sudah dipakai pada resep',
          code: 'P0001',
        ),
      );
      expect(lockedUnit, isA<ValidationFailure>());
      expect(lockedUnit.actionHint, contains('Satuan dasar terkunci'));

      final tooBig = AppErrorMapper.map(
        const StorageException(
          'The object exceeded the maximum allowed size',
          statusCode: '413',
        ),
      );
      expect(tooBig, isA<StorageFailure>());
      expect(tooBig.message, contains('300 KB'));
    });
  });
}
