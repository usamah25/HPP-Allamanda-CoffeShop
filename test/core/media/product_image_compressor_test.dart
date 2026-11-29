import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/media/product_image_compressor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdaptiveProductImageCompressor', () {
    test('uses WebP primary format and returns matching extension and MIME', () async {
      final calls = <(int, int, CompressedImageFormat)>[];
      final compressor = AdaptiveProductImageCompressor(
        maxBytes: 200 * 1024,
        encoder: (input, {required maxSide, required quality, required format}) async {
          calls.add((maxSide, quality, format));
          return Uint8List(120 * 1024); // 120 KB
        },
      );

      final result = await compressor.compress(Uint8List(500 * 1024));
      expect(result.format, CompressedImageFormat.webp);
      expect(result.extension, 'webp');
      expect(result.mimeType, 'image/webp');
      expect(result.sizeBytes, 120 * 1024);
      expect(calls.length, 1);
      expect(calls.first, (1080, 82, CompressedImageFormat.webp));
    });

    test('steps down quality and dimension until output is <= 200 KB', () async {
      final calls = <(int, int)>[];
      final compressor = AdaptiveProductImageCompressor(
        maxBytes: 200 * 1024,
        encoder: (input, {required maxSide, required quality, required format}) async {
          calls.add((maxSide, quality));
          if (maxSide == 800 && quality == 65) {
            return Uint8List(180 * 1024);
          }
          return Uint8List(260 * 1024);
        },
      );

      final result = await compressor.compress(Uint8List(900 * 1024));
      expect(result.format, CompressedImageFormat.webp);
      expect(result.sizeBytes, 180 * 1024);
      expect(calls, [(1080, 82), (1080, 72), (1080, 60), (800, 65)]);
    });

    test('falls back to JPEG with matching .jpg extension and image/jpeg MIME when WebP fails', () async {
      final formatsTried = <CompressedImageFormat>[];
      final compressor = AdaptiveProductImageCompressor(
        maxBytes: 200 * 1024,
        encoder: (input, {required maxSide, required quality, required format}) async {
          formatsTried.add(format);
          if (format == CompressedImageFormat.webp) {
            throw UnsupportedError('WebP unavailable');
          }
          return Uint8List(150 * 1024);
        },
      );

      final result = await compressor.compress(Uint8List(400 * 1024));
      expect(result.format, CompressedImageFormat.jpeg);
      expect(result.extension, 'jpg');
      expect(result.mimeType, 'image/jpeg');
      expect(formatsTried, [CompressedImageFormat.webp, CompressedImageFormat.jpeg]);
    });

    test('rejects empty bytes and images still > 200 KB after all steps', () async {
      final compressor = AdaptiveProductImageCompressor(
        maxBytes: 200 * 1024,
        encoder: (input, {required maxSide, required quality, required format}) async {
          return Uint8List(250 * 1024);
        },
      );

      await expectLater(
        compressor.compress(Uint8List(0)),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        compressor.compress(Uint8List(1024 * 1024)),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.message,
            'message',
            contains('200 KB'),
          ),
        ),
      );
    });
  });
}
