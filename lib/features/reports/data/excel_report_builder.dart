import 'dart:typed_data';

import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:decimal/decimal.dart';
import 'package:excel/excel.dart';

/// Generates structured `.xlsx` workbooks (`US-604`, `P6-04`, `P6-05`) using `excel ^4.0.6`.
///
/// IMPORTANT: ALWAYS calls `excel.encode()` and returns raw [Uint8List] bytes —
/// NEVER calls `excel.save()`, so file saving/sharing works consistently across
/// Android (`share_plus`) and Chrome Web (`package:web` Blob download).
abstract final class ExcelReportBuilder {
  /// Builds a structured `.xlsx` Period Report (`Ringkasan`, `Riwayat_HPP`, `Rekonsiliasi`,
  /// and optional `Pengeluaran` when operational expenses are supplied).
  static Uint8List buildPeriodReportExcel({
    required String workspaceName,
    required DateTime period,
    required List<CalculationRecord> snapshots,
    PeriodReconciliation? reconciliation,
    ExpensePeriodSummary? expenseSummary,
    List<ExpenseRecord> expenses = const [],
    FullCostReconciliation? fullReconciliation,
    String dataStatusLabel = 'Data Aktual',
    DateTime? generatedAt,
  }) {
    final excel = Excel.createExcel();
    final printedAt = generatedAt ?? DateTime.now();

    // Sheet 1: Ringkasan (rename default Sheet1 so no stray blank tab remains)
    excel.rename('Sheet1', 'Ringkasan');
    final summary = excel['Ringkasan'];
    summary.appendRow([TextCellValue('Laporan'), TextCellValue('Allamanda HPP — Laporan Periode')]);
    summary.appendRow([TextCellValue('Workspace'), TextCellValue(workspaceName)]);
    summary.appendRow([TextCellValue('Periode'), TextCellValue(formatPeriodIndonesian(period))]);
    summary.appendRow([TextCellValue('Waktu Cetak'), TextCellValue(formatTimestampIndonesian(printedAt))]);
    summary.appendRow([TextCellValue('Status Data'), TextCellValue(dataStatusLabel)]);
    summary.appendRow([TextCellValue('Jumlah Menu Tersimpan'), IntCellValue(snapshots.length)]);
    if (reconciliation != null && !reconciliation.isEmpty) {
      summary.appendRow([TextCellValue('Total Biaya Sumber Daya (Rp)'), _numCell(reconciliation.resourceTotal)]);
      summary.appendRow([TextCellValue('Biaya Dialokasikan (Rp)'), _numCell(reconciliation.allocatedTotal)]);
      summary.appendRow([TextCellValue('Biaya Belum Dialokasikan (Rp)'), _numCell(reconciliation.unallocatedTotal)]);
      summary.appendRow([TextCellValue('Biaya Terserap Menu (Rp)'), _numCell(reconciliation.absorbedTotal)]);
      summary.appendRow([TextCellValue('Kapasitas Menganggur (Rp)'), _numCell(reconciliation.unusedTotal)]);
      summary.appendRow([TextCellValue('Persentase Menganggur (%)'), _numCell(reconciliation.unusedPercentOfPool)]);
    }
    if (expenseSummary != null && !expenseSummary.isEmpty) {
      summary.appendRow([TextCellValue('Jumlah Transaksi Pengeluaran'), IntCellValue(expenseSummary.transactionCount)]);
      summary.appendRow([TextCellValue('Total Pengeluaran Periode (Rp)'), _numCell(expenseSummary.totalAll)]);
      summary.appendRow([TextCellValue('Pengeluaran Kas (Rp)'), _numCell(expenseSummary.totalCash)]);
      summary.appendRow([TextCellValue('Pengeluaran Non-Kas (Rp)'), _numCell(expenseSummary.totalNonCash)]);
      summary.appendRow([TextCellValue('Bahan Baku / Nota (Rp)'), _numCell(expenseSummary.directMaterialTotal)]);
      summary.appendRow([TextCellValue('Tenaga Kerja ABC (Rp)'), _numCell(expenseSummary.abcLaborTotal)]);
      summary.appendRow([TextCellValue('Overhead ABC (Rp)'), _numCell(expenseSummary.abcOverheadTotal)]);
      summary.appendRow([TextCellValue('Biaya Non-HPP / Periode (Rp)'), _numCell(expenseSummary.periodExpenseTotal)]);
      summary.appendRow([TextCellValue('Pengeluaran Tak Terduga (Rp)'), _numCell(expenseSummary.unexpectedExpenseTotal)]);
    }
    if (fullReconciliation != null) {
      summary.appendRow([TextCellValue('Selisih Sinkronisasi ABC (Rp)'), _numCell(fullReconciliation.syncGap)]);
      summary.appendRow([TextCellValue('Konsumsi Teoritis Resep (Rp)'), _numCell(fullReconciliation.theoreticalRecipeMaterial)]);
      summary.appendRow([TextCellValue('Selisih Belanja vs Resep (Rp)'), _numCell(fullReconciliation.materialPurchaseVariance)]);
    }

    // Sheet 2: Riwayat_HPP
    final historySheet = excel['Riwayat_HPP'];
    historySheet.appendRow([
      TextCellValue('ID Snapshot'),
      TextCellValue('Menu'),
      TextCellValue('Periode'),
      TextCellValue('Waktu Simpan'),
      TextCellValue('Mode Kapasitas'),
      TextCellValue('Hasil Batch'),
      TextCellValue('Bahan Baku (Rp)'),
      TextCellValue('Tenaga Kerja (Rp)'),
      TextCellValue('Overhead (Rp)'),
      TextCellValue('Total Batch (Rp)'),
      TextCellValue('HPP per Unit (Rp)'),
      TextCellValue('Metode Harga'),
      TextCellValue('Persen (%)'),
      TextCellValue('Kelipatan (Rp)'),
      TextCellValue('Harga Jual (Rp)'),
      TextCellValue('Laba per Unit (Rp)'),
      TextCellValue('Versi Rumus'),
    ]);
    for (final r in snapshots) {
      historySheet.appendRow([
        TextCellValue(r.id),
        TextCellValue(r.productName),
        TextCellValue(formatPeriodSql(r.period)),
        TextCellValue(formatTimestampIndonesian(r.calculatedAt)),
        TextCellValue(r.capacityMode.label),
        _numCell(r.yieldQty),
        _numCell(r.materialCost),
        _numCell(r.laborCost),
        _numCell(r.overheadCost),
        _numCell(r.totalCost),
        _numCell(r.unitCost),
        TextCellValue(r.pricingMethod.label),
        _numCell(r.pricingPercent),
        IntCellValue(r.roundingStep),
        _numCell(r.suggestedPrice),
        _numCell(r.profitPerUnit),
        IntCellValue(r.formulaVersion),
      ]);
    }

    // Sheet 3: Rekonsiliasi
    final reconSheet = excel['Rekonsiliasi'];
    reconSheet.appendRow([
      TextCellValue('Aktivitas'),
      TextCellValue('Kelas Biaya'),
      TextCellValue('Cost Driver'),
      TextCellValue('Pool Biaya (Rp)'),
      TextCellValue('Kapasitas'),
      TextCellValue('Terpakai'),
      TextCellValue('Tarif (Rp)'),
      TextCellValue('Terserap (Rp)'),
      TextCellValue('Menganggur (Rp)'),
    ]);
    if (reconciliation != null) {
      for (final a in reconciliation.activities) {
        reconSheet.appendRow([
          TextCellValue(a.activityName),
          TextCellValue(a.isLabor ? 'Tenaga Kerja' : 'Overhead'),
          TextCellValue(a.driverName),
          _numCell(a.pool),
          a.capacityQty == null ? TextCellValue('') : _numCell(a.capacityQty!),
          _numCell(a.consumedQty),
          a.rate == null ? TextCellValue('') : _numCell(a.rate!),
          _numCell(a.absorbed),
          _numCell(a.unused),
        ]);
      }
    }

    // Sheet 4: Pengeluaran (added whenever operational expenses or non-empty summary are supplied)
    if (expenses.isNotEmpty ||
        (expenseSummary != null && !expenseSummary.isEmpty)) {
      final expSheet = excel['Pengeluaran'];
      expSheet.appendRow([
        TextCellValue('Tanggal'),
        TextCellValue('Periode'),
        TextCellValue('Nama Transaksi'),
        TextCellValue('Kategori'),
        TextCellValue('Klasifikasi'),
        TextCellValue('Masuk ABC'),
        TextCellValue('Mode Alokasi'),
        TextCellValue('Metode Pembayaran'),
        TextCellValue('Nominal (Rp)'),
        TextCellValue('Status Data'),
        TextCellValue('Bukti / Sumber'),
        TextCellValue('Catatan'),
      ]);
      for (final e in expenses) {
        expSheet.appendRow([
          TextCellValue(formatDateSql(e.transactionDate)),
          TextCellValue(formatPeriodSql(e.period)),
          TextCellValue(e.name),
          TextCellValue(e.categoryName ?? ''),
          TextCellValue(e.classification.label),
          TextCellValue(e.classification.isAbcEligible ? 'Ya' : 'Tidak'),
          TextCellValue(
            e.classification.isAbcEligible ? e.allocationMode.label : '-',
          ),
          TextCellValue(e.paymentMethod.label),
          _numCell(e.amount),
          TextCellValue(e.isEstimate ? 'Estimasi' : 'Aktual'),
          TextCellValue(e.sourceNote ?? ''),
          TextCellValue(e.notes ?? ''),
        ]);
      }
    }

    excel.setDefaultSheet('Ringkasan');
    final bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Gagal membuat file Excel laporan periode.');
    }
    return Uint8List.fromList(bytes);
  }

  /// Builds a 3-sheet `.xlsx` Single Snapshot Sheet
  /// (`Ringkasan_Snapshot`, `Rincian_Bahan`, `Rincian_Aktivitas`).
  static Uint8List buildSingleSnapshotExcel({
    required String workspaceName,
    required CalculationRecord record,
    String dataStatusLabel = 'Snapshot Permanen Server',
    DateTime? generatedAt,
  }) {
    final excel = Excel.createExcel();
    final printedAt = generatedAt ?? DateTime.now();

    // Sheet 1: Ringkasan_Snapshot
    excel.rename('Sheet1', 'Ringkasan_Snapshot');
    final summary = excel['Ringkasan_Snapshot'];
    summary.appendRow([TextCellValue('Laporan'), TextCellValue('Allamanda HPP — Lembar Rincian Snapshot')]);
    summary.appendRow([TextCellValue('Workspace'), TextCellValue(workspaceName)]);
    summary.appendRow([TextCellValue('ID Snapshot'), TextCellValue(record.id)]);
    summary.appendRow([TextCellValue('Menu'), TextCellValue(record.productName)]);
    summary.appendRow([TextCellValue('Periode'), TextCellValue(formatPeriodSql(record.period))]);
    summary.appendRow([TextCellValue('Waktu Simpan'), TextCellValue(formatTimestampIndonesian(record.calculatedAt))]);
    summary.appendRow([TextCellValue('Waktu Cetak'), TextCellValue(formatTimestampIndonesian(printedAt))]);
    summary.appendRow([TextCellValue('Status Data'), TextCellValue(dataStatusLabel)]);
    summary.appendRow([TextCellValue('Mode Kapasitas'), TextCellValue(record.capacityMode.label)]);
    summary.appendRow([TextCellValue('Hasil per Batch'), _numCell(record.yieldQty)]);
    summary.appendRow([TextCellValue('Bahan Baku (Rp)'), _numCell(record.materialCost)]);
    summary.appendRow([TextCellValue('Tenaga Kerja (Rp)'), _numCell(record.laborCost)]);
    summary.appendRow([TextCellValue('Overhead (Rp)'), _numCell(record.overheadCost)]);
    summary.appendRow([TextCellValue('Total Biaya Batch (Rp)'), _numCell(record.totalCost)]);
    summary.appendRow([TextCellValue('HPP per Unit (Rp)'), _numCell(record.unitCost)]);
    summary.appendRow([TextCellValue('Metode Harga'), TextCellValue(record.pricingMethod.label)]);
    summary.appendRow([TextCellValue('Persentase Harga (%)'), _numCell(record.pricingPercent)]);
    summary.appendRow([TextCellValue('Harga Sebelum Bulat (Rp)'), _numCell(record.rawPrice)]);
    summary.appendRow([TextCellValue('Kelipatan Pembulatan (Rp)'), IntCellValue(record.roundingStep)]);
    summary.appendRow([TextCellValue('Harga Jual Disarankan (Rp)'), _numCell(record.suggestedPrice)]);
    summary.appendRow([TextCellValue('Estimasi Laba per Unit (Rp)'), _numCell(record.profitPerUnit)]);
    summary.appendRow([TextCellValue('Versi Rumus'), IntCellValue(record.formulaVersion)]);

    // Sheet 2: Rincian_Bahan
    final ingredientsSheet = excel['Rincian_Bahan'];
    ingredientsSheet.appendRow([
      TextCellValue('Bahan Baku'),
      TextCellValue('Takaran Dasar'),
      TextCellValue('Satuan'),
      TextCellValue('Susut (%)'),
      TextCellValue('Harga Satuan (Rp)'),
      TextCellValue('Biaya (Rp)'),
    ]);
    for (final ing in record.ingredients) {
      ingredientsSheet.appendRow([
        TextCellValue(ing.ingredient),
        _numCell(ing.qtyBase),
        TextCellValue(ing.unit),
        _numCell(ing.wastePct * Decimal.fromInt(100)),
        _numCell(ing.unitCost),
        _numCell(ing.cost),
      ]);
    }

    // Sheet 3: Rincian_Aktivitas
    final activitiesSheet = excel['Rincian_Aktivitas'];
    activitiesSheet.appendRow([
      TextCellValue('Aktivitas'),
      TextCellValue('Kelas Biaya'),
      TextCellValue('Cost Driver'),
      TextCellValue('Tarif (Rp)'),
      TextCellValue('Pemakaian per Batch'),
      TextCellValue('Biaya (Rp)'),
    ]);
    for (final act in record.activities) {
      activitiesSheet.appendRow([
        TextCellValue(act.activity),
        TextCellValue(act.isLabor ? 'Tenaga Kerja' : 'Overhead'),
        TextCellValue(act.driver),
        _numCell(act.rate),
        _numCell(act.usagePerBatch),
        _numCell(act.cost),
      ]);
    }

    excel.setDefaultSheet('Ringkasan_Snapshot');
    final bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Gagal membuat file Excel rincian snapshot.');
    }
    return Uint8List.fromList(bytes);
  }

  /// Stores display-only snapshot numbers as native Excel numeric cells (`IntCellValue` or `DoubleCellValue`).
  static CellValue _numCell(Decimal value) {
    if (value.isInteger) {
      final parsedInt = int.tryParse(value.toString());
      if (parsedInt != null) {
        return IntCellValue(parsedInt);
      }
    }
    return DoubleCellValue(value.toDouble());
  }
}
