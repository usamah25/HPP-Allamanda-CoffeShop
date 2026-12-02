import 'package:allamanda_hpp/features/reports/data/report_filename.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Report filename sanitization (US-604)', () {
    test('strips traversal sequences, slashes, and invalid characters cleanly', () {
      expect(
        sanitizeFilenameSegment('../Allamanda / Kopi: Bintaro?*'),
        'Allamanda_Kopi_Bintaro',
      );
      expect(sanitizeFilenameSegment('   ///:::   '), 'Laporan');
    });

    test('builds period report and single snapshot filenames with normalized YYYY-MM', () {
      expect(
        buildPeriodReportFilename(
          workspaceName: 'Allamanda Kopi Bintaro',
          period: DateTime(2026, 12, 15),
          extension: 'pdf',
        ),
        'Laporan_HPP_Allamanda_Kopi_Bintaro_2026-12.pdf',
      );
      expect(
        buildSingleSnapshotFilename(
          productName: 'Es Kopi Gula Aren (L)',
          period: DateTime(2026, 12, 1),
          extension: '.XLSX',
        ),
        'Rincian_HPP_Es_Kopi_Gula_Aren_L_2026-12.xlsx',
      );
    });
  });
}
