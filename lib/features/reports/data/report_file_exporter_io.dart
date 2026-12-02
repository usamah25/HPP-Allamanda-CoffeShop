import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

const String _xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Future<void> exportPdfBytes({
  required Uint8List bytes,
  required String filename,
}) async {
  await Printing.sharePdf(bytes: bytes, filename: filename);
}

Future<void> exportExcelBytes({
  required Uint8List bytes,
  required String filename,
}) async {
  final file = XFile.fromData(
    bytes,
    name: filename,
    mimeType: _xlsxMimeType,
  );
  await SharePlus.instance.share(
    ShareParams(
      files: [file],
      fileNameOverrides: [filename],
    ),
  );
}
