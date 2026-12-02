import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reports/data/excel_report_builder.dart';
import 'package:decimal/decimal.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fx01_hpp_json.dart';

CalculationRecord _fx01Record() {
  final snapshot = Map<String, dynamic>.from(fx01EsKopiJson());
  snapshot['pricing'] = <String, dynamic>{
    'method': 'margin',
    'percent': 55.0,
    'raw_price': 27566.666667,
    'rounding_step': 500,
    'suggested_price': 28000.0,
    'profit_per_unit': 15595.0,
  };
  return SupabaseCalculationHistoryRepository.mapRow({
    'id': 'calc-fx01',
    'workspace_id': 'ws-1',
    'product_id': 'prod-aren',
    'product_name': 'Es Kopi Gula Aren',
    'period': '2026-12-01',
    'calculated_at': '2026-12-02T08:00:00Z',
    'created_by': 'u-1',
    'yield_qty': 1.0,
    'material_cost': 11115.0,
    'labor_cost': 950.0,
    'overhead_cost': 340.0,
    'total_cost': 12405.0,
    'unit_cost': 12405.0,
    'capacity_mode': 'capacity',
    'pricing_method': 'margin',
    'pricing_percent': 55.0,
    'suggested_price': 28000.0,
    'formula_version': 1,
    'snapshot': snapshot,
  });
}

PeriodReconciliation _fx01Recon() => PeriodReconciliation(
      period: DateTime(2026, 12, 1),
      resourceTotal: Decimal.fromInt(10000000),
      allocatedTotal: Decimal.fromInt(10000000),
      unallocatedTotal: Decimal.zero,
      absorbedTotal: Decimal.fromInt(8800000),
      unusedTotal: Decimal.fromInt(1200000),
      activities: [
        ActivityReconciliationItem(
          activityId: 'act-1',
          activityName: 'Meracik minuman',
          costClass: 'labor',
          driverName: 'menit barista',
          pool: Decimal.fromInt(6000000),
          capacityQty: Decimal.fromInt(12000),
          consumedQty: Decimal.fromInt(10560),
          rate: Decimal.fromInt(500),
          absorbed: Decimal.fromInt(5280000),
          unused: Decimal.fromInt(720000),
        ),
      ],
    );

void main() {
  group('ExcelReportBuilder (US-604)', () {
    test('Period Report .xlsx encodes via excel.encode() with valid PK header and round-trip numeric parity', () {
      final record = _fx01Record();
      final recon = _fx01Recon();

      final bytes = ExcelReportBuilder.buildPeriodReportExcel(
        workspaceName: 'Allamanda Kopi Bintaro',
        period: DateTime(2026, 12, 1),
        snapshots: [record],
        reconciliation: recon,
        dataStatusLabel: 'Data Aktual',
        generatedAt: DateTime(2026, 12, 2, 15, 0),
      );

      // Valid OOXML ZIP magic header 'PK'
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      // Round-trip decode and assert exact structure & numeric parity
      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys.toSet(), {
        'Ringkasan',
        'Riwayat_HPP',
        'Rekonsiliasi',
      });
      expect(decoded.tables.containsKey('Sheet1'), isFalse);

      final historyRows = decoded.tables['Riwayat_HPP']!.rows;
      expect(historyRows.length, 2); // header + 1 snapshot row
      // Column 1: Menu, Column 10: HPP per Unit, Column 14: Harga Jual
      expect(historyRows[1][1]?.value.toString(), 'Es Kopi Gula Aren');
      expect((historyRows[1][10]?.value as IntCellValue).value, 12405);
      expect((historyRows[1][14]?.value as IntCellValue).value, 28000);

      final reconRows = decoded.tables['Rekonsiliasi']!.rows;
      expect(reconRows.length, 2);
      expect(reconRows[1][0]?.value.toString(), 'Meracik minuman');
      expect((reconRows[1][3]?.value as IntCellValue).value, 6000000);
    });

    test('Single Snapshot .xlsx contains Ringkasan_Snapshot, Rincian_Bahan (5 rows), and Rincian_Aktivitas (4 rows)', () {
      final record = _fx01Record();
      final bytes = ExcelReportBuilder.buildSingleSnapshotExcel(
        workspaceName: 'Allamanda Kopi Bintaro',
        record: record,
        generatedAt: DateTime(2026, 12, 2, 15, 0),
      );

      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys.toSet(), {
        'Ringkasan_Snapshot',
        'Rincian_Bahan',
        'Rincian_Aktivitas',
      });
      expect(decoded.tables.containsKey('Sheet1'), isFalse);

      // Header + 5 FX-01 ingredients
      expect(decoded.tables['Rincian_Bahan']!.rows.length, 6);
      // Header + 4 FX-01 activities (2 labor + 2 overhead)
      expect(decoded.tables['Rincian_Aktivitas']!.rows.length, 5);
    });
  });
}
