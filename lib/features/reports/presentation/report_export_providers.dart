import 'package:allamanda_hpp/features/reports/data/report_file_exporter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final reportFileExporterProvider = Provider<ReportFileExporter>((ref) {
  return const PlatformReportFileExporter();
});
