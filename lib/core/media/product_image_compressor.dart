import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Supported output formats with guaranteed matching file extension and MIME type.
enum CompressedImageFormat {
  webp(extension: 'webp', mimeType: 'image/webp'),
  jpeg(extension: 'jpg', mimeType: 'image/jpeg');

  const CompressedImageFormat({
    required this.extension,
    required this.mimeType,
  });

  final String extension;
  final String mimeType;
}

/// Result of client-side product photo compression.
class CompressedImage {
  const CompressedImage({
    required this.bytes,
    required this.format,
  });

  final Uint8List bytes;
  final CompressedImageFormat format;

  String get extension => format.extension;
  String get mimeType => format.mimeType;
  int get sizeBytes => bytes.length;
}

typedef ImageEncodeFn = Future<Uint8List?> Function(
  Uint8List input, {
  required int maxSide,
  required int quality,
  required CompressedImageFormat format,
});

/// Abstraction for compressing optional menu photos prior to Storage upload.
abstract interface class ProductImageCompressor {
  Future<CompressedImage> compress(Uint8List rawBytes);
}

/// Adaptive compressor: WebP primary with JPEG fallback, targeting <= 200 KB
/// while preserving perceptual quality (`docs/03 §6`, US-303).
class AdaptiveProductImageCompressor implements ProductImageCompressor {
  AdaptiveProductImageCompressor({
    ImageEncodeFn? encoder,
    this.maxBytes = defaultMaxBytes,
  }) : _encoder = encoder ?? _defaultEncoder;

  static const int defaultMaxBytes = 200 * 1024; // 200 KB client target

  static const List<({int maxSide, int quality})> _ladder = [
    (maxSide: 1080, quality: 82),
    (maxSide: 1080, quality: 72),
    (maxSide: 1080, quality: 60),
    (maxSide: 800, quality: 65),
    (maxSide: 800, quality: 55),
  ];

  final ImageEncodeFn _encoder;
  final int maxBytes;

  @override
  Future<CompressedImage> compress(Uint8List rawBytes) async {
    if (rawBytes.isEmpty) {
      throw const ValidationFailure(
        message: 'Berkas foto kosong atau tidak dapat dibaca.',
        actionHint: 'Pilih foto lain dari galeri atau kamera.',
      );
    }

    // Try WebP first (primary format).
    final webpAttempt = await _tryFormat(rawBytes, CompressedImageFormat.webp);
    if (webpAttempt.result != null) {
      return webpAttempt.result!;
    }

    // Fall back to JPEG if WebP encoding is unsupported/failed on the device.
    if (webpAttempt.encoderFailed) {
      final jpegAttempt =
          await _tryFormat(rawBytes, CompressedImageFormat.jpeg);
      if (jpegAttempt.result != null) {
        return jpegAttempt.result!;
      }
      if (jpegAttempt.encoderFailed) {
        throw const StorageFailure(
          message: 'Gagal mengompresi foto pada perangkat ini.',
          actionHint: 'Coba pilih foto berformat JPEG/PNG lain.',
        );
      }
    }

    throw const ValidationFailure(
      message: 'Ukuran foto masih melebihi 200 KB setelah dikompresi.',
      actionHint: 'Pilih foto dengan resolusi lebih kecil atau potong gambar terlebih dahulu.',
    );
  }

  Future<({CompressedImage? result, bool encoderFailed})> _tryFormat(
    Uint8List rawBytes,
    CompressedImageFormat format,
  ) async {
    var anyEncoded = false;
    for (final step in _ladder) {
      Uint8List? output;
      try {
        output = await _encoder(
          rawBytes,
          maxSide: step.maxSide,
          quality: step.quality,
          format: format,
        );
      } catch (_) {
        return (result: null, encoderFailed: true);
      }

      if (output == null || output.isEmpty) {
        return (result: null, encoderFailed: !anyEncoded);
      }
      anyEncoded = true;
      if (output.length <= maxBytes) {
        return (
          result: CompressedImage(bytes: output, format: format),
          encoderFailed: false,
        );
      }
    }
    return (result: null, encoderFailed: false);
  }

  static Future<Uint8List?> _defaultEncoder(
    Uint8List input, {
    required int maxSide,
    required int quality,
    required CompressedImageFormat format,
  }) {
    final compressFormat = switch (format) {
      CompressedImageFormat.webp => CompressFormat.webp,
      CompressedImageFormat.jpeg => CompressFormat.jpeg,
    };

    return FlutterImageCompress.compressWithList(
      input,
      minWidth: maxSide,
      minHeight: maxSide,
      quality: quality,
      autoCorrectionAngle: true,
      format: compressFormat,
      keepExif: false,
    );
  }
}
