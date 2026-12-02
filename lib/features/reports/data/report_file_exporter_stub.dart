import 'dart:typed_data';

Future<void> exportPdfBytes({
  required Uint8List bytes,
  required String filename,
}) {
  throw UnsupportedError('Ekspor PDF tidak didukung pada platform ini.');
}

Future<void> exportExcelBytes({
  required Uint8List bytes,
  required String filename,
}) {
  throw UnsupportedError('Ekspor Excel tidak didukung pada platform ini.');
}
