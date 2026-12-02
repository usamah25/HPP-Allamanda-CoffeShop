import 'dart:typed_data';

import 'package:allamanda_hpp/features/reports/data/report_file_exporter_stub.dart'
    if (dart.library.js_interop) 'package:allamanda_hpp/features/reports/data/report_file_exporter_web.dart'
    if (dart.library.io) 'package:allamanda_hpp/features/reports/data/report_file_exporter_io.dart'
    as impl;

/// Cross-platform file exporter for PDF and Excel report bytes (`US-604`).
///
/// - PDF: uses `printing` (`Printing.sharePdf`) on both Android & Chrome Web.
/// - Excel (`.xlsx`): uses `share_plus` on Android/IO and `package:web` Blob download on Chrome Web.
abstract interface class ReportFileExporter {
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  });

  Future<void> exportExcel({
    required Uint8List bytes,
    required String filename,
  });
}

class PlatformReportFileExporter implements ReportFileExporter {
  const PlatformReportFileExporter();

  @override
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  }) => impl.exportPdfBytes(bytes: bytes, filename: filename);

  @override
  Future<void> exportExcel({
    required Uint8List bytes,
    required String filename,
  }) => impl.exportExcelBytes(bytes: bytes, filename: filename);
}
