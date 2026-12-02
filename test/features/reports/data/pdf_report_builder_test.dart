import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reports/data/pdf_report_builder.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fx01_hpp_json.dart';

PdfFontBundle _loadOutfitFontsFromDisk() {
  ByteData read(String path) {
    final bytes = File(path).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }

  return PdfFontBundle.fromBytes(
    regular: read('assets/fonts/Outfit-Regular.ttf'),
    medium: read('assets/fonts/Outfit-Medium.ttf'),
    semiBold: read('assets/fonts/Outfit-SemiBold.ttf'),
  );
}

CalculationRecord _fx01Record({String id = 'calc-1', String? nameOverride}) {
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
    'id': id,
    'workspace_id': 'ws-1',
    'product_id': 'prod-aren',
    'product_name': nameOverride ?? 'Es Kopi Gula Aren',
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
  group('PdfReportBuilder (US-604)', () {
    test('builds valid multi-page Period Report PDF with bundled Outfit TTF fonts (40 rows stress test)', () async {
      final fonts = _loadOutfitFontsFromDisk();
      final snapshots = [
        for (var i = 1; i <= 40; i++)
          _fx01Record(id: 'calc-$i', nameOverride: 'Menu Kopi #$i'),
      ];

      final bytes = await PdfReportBuilder.buildPeriodReportPdf(
        workspaceName: 'Allamanda Kopi Bintaro',
        period: DateTime(2026, 12, 1),
        snapshots: snapshots,
        reconciliation: _fx01Recon(),
        dataStatusLabel: 'Terdapat Estimasi (2/10 masukan)',
        generatedAt: DateTime(2026, 12, 2, 15, 0),
        fonts: fonts,
      );

      expect(bytes.length, greaterThan(5000));
      final header = ascii.decode(bytes.sublist(0, 5));
      expect(header, '%PDF-');
      final tail = latin1.decode(bytes.sublist(bytes.length - 32));
      expect(tail, contains('%%EOF'));
    });

    test('builds valid Single Snapshot Detail PDF with bundled Outfit TTF fonts', () async {
      final fonts = _loadOutfitFontsFromDisk();
      final bytes = await PdfReportBuilder.buildSingleSnapshotPdf(
        workspaceName: 'Allamanda Kopi Bintaro',
        record: _fx01Record(),
        generatedAt: DateTime(2026, 12, 2, 15, 0),
        fonts: fonts,
      );

      expect(bytes.length, greaterThan(4000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      final tail = latin1.decode(bytes.sublist(bytes.length - 32));
      expect(tail, contains('%%EOF'));
    });
    testWidgets('PdfFontBundle.loadBundled loads Outfit TTF directly from rootBundle without Helvetica fallback', (
      tester,
    ) async {
      final bundle = await PdfFontBundle.loadBundled(allowFallback: false);
      expect(bundle.regular, isNotNull);
      expect(bundle.semiBold, isNotNull);
    });
  });
}
