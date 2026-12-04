import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Bundled Outfit TTF fonts (SIL OFL 1.1) for offline-consistent PDF rendering
/// across Android, Chrome Web, and headless tests.
class PdfFontBundle {
  const PdfFontBundle({
    required this.regular,
    required this.medium,
    required this.semiBold,
  });

  final pw.Font regular;
  final pw.Font medium;
  final pw.Font semiBold;

  pw.ThemeData toPdfTheme() => pw.ThemeData.withFont(
        base: regular,
        bold: semiBold,
        italic: regular,
        boldItalic: semiBold,
      );

  static PdfFontBundle fallbackHelvetica() => PdfFontBundle(
        regular: pw.Font.helvetica(),
        medium: pw.Font.helvetica(),
        semiBold: pw.Font.helveticaBold(),
      );

  static PdfFontBundle fromBytes({
    required ByteData regular,
    required ByteData medium,
    required ByteData semiBold,
  }) {
    ByteData normalized(ByteData d) {
      if (d.offsetInBytes == 0 && d.lengthInBytes == d.buffer.lengthInBytes) {
        return d;
      }
      final copy = Uint8List.fromList(
        d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes),
      );
      return ByteData.sublistView(copy);
    }

    return PdfFontBundle(
      regular: pw.Font.ttf(normalized(regular)),
      medium: pw.Font.ttf(normalized(medium)),
      semiBold: pw.Font.ttf(normalized(semiBold)),
    );
  }

  static PdfFontBundle? _cachedBundled;

  static Future<PdfFontBundle> loadBundled({bool allowFallback = true}) async {
    if (_cachedBundled != null) return _cachedBundled!;
    try {
      final regular = await rootBundle.load('assets/fonts/Outfit-Regular.ttf');
      final medium = await rootBundle.load('assets/fonts/Outfit-Medium.ttf');
      final semiBold = await rootBundle.load('assets/fonts/Outfit-SemiBold.ttf');
      final bundle = fromBytes(
        regular: regular,
        medium: medium,
        semiBold: semiBold,
      );
      _cachedBundled = bundle;
      return bundle;
    } catch (_) {
      if (!allowFallback) rethrow;
      return fallbackHelvetica();
    }
  }
}

/// Generates A4 editorial PDF reports (`US-604`, `P6-05`):
/// 1. Period Report (Reconciliation + Latest Immutable Menu Snapshots)
/// 2. Single Calculation Snapshot Detail Sheet
abstract final class PdfReportBuilder {
  static final PdfColor _accent = PdfColor.fromHex('#F26A1B');
  static final PdfColor _ink = PdfColor.fromHex('#111111');
  static final PdfColor _muted = PdfColor.fromHex('#666666');
  static final PdfColor _line = PdfColor.fromHex('#E2E2E2');
  static final PdfColor _surface = PdfColor.fromHex('#F7F7F7');
  static final PdfColor _warnBg = PdfColor.fromHex('#FFF6E5');
  static final PdfColor _warnText = PdfColor.fromHex('#7A5410');

  static String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

  static String _num(Decimal v, {int digits = 2}) =>
      CurrencyFormatter.formatDecimal(v, maxFractionDigits: digits);

  /// Builds a multi-page A4 Period Report PDF combining reconciliation, immutable snapshots,
  /// and optional operational expense summary & transaction ledger (Phase 7).
  static Future<Uint8List> buildPeriodReportPdf({
    required String workspaceName,
    required DateTime period,
    required List<CalculationRecord> snapshots,
    PeriodReconciliation? reconciliation,
    ExpensePeriodSummary? expenseSummary,
    List<ExpenseRecord> expenses = const [],
    FullCostReconciliation? fullReconciliation,
    String dataStatusLabel = 'Data Aktual',
    DateTime? generatedAt,
    PdfFontBundle? fonts,
  }) async {
    final fontBundle = fonts ?? await PdfFontBundle.loadBundled();
    final printedAt = generatedAt ?? DateTime.now();
    final doc = pw.Document(
      title: 'Laporan HPP Periode ${formatPeriodIndonesian(period)}',
      author: workspaceName,
      theme: fontBundle.toPdfTheme(),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
        header: (context) => _pageHeader(
          title: 'Laporan HPP Periode',
          subtitle: '$workspaceName  ·  ${formatPeriodIndonesian(period)}',
          rightMeta: 'Dicetak ${formatTimestampIndonesian(printedAt)}',
          fontBundle: fontBundle,
        ),
        footer: (context) => _pageFooter(context, dataStatusLabel),
        build: (context) {
          final widgets = <pw.Widget>[
            _statusBanner(
              'Status data: $dataStatusLabel. Semua angka HPP berasal dari snapshot '
              'permanen server PostgreSQL.',
              isEstimate: dataStatusLabel.toLowerCase().contains('estimasi'),
            ),
            pw.SizedBox(height: 14),
          ];

          if (reconciliation != null && !reconciliation.isEmpty) {
            widgets.addAll([
              _sectionTitle('1. Ringkasan Rekonsiliasi Biaya Periode', fontBundle),
              pw.SizedBox(height: 6),
              _kvTable([
                ['Total biaya sumber daya', _rp(reconciliation.resourceTotal)],
                ['Biaya dialokasikan (100%)', _rp(reconciliation.allocatedTotal)],
                ['Biaya belum dialokasikan', _rp(reconciliation.unallocatedTotal)],
                ['Biaya terserap oleh menu', _rp(reconciliation.absorbedTotal)],
                [
                  'Kapasitas menganggur',
                  '${_rp(reconciliation.unusedTotal)} (${_num(reconciliation.unusedPercentOfPool, digits: 1)}%)',
                ],
              ], fontBundle),
              if (reconciliation.activities.isNotEmpty) ...[
                pw.SizedBox(height: 10),
                _dataTable(
                  headers: const [
                    'Aktivitas',
                    'Kelas',
                    'Driver',
                    'Pool',
                    'Tarif',
                    'Terserap',
                    'Menganggur',
                  ],
                  rows: [
                    for (final a in reconciliation.activities)
                      [
                        a.activityName,
                        a.isLabor ? 'Tenaga' : 'Overhead',
                        a.driverName,
                        _rp(a.pool),
                        a.rate == null ? '—' : _rp(a.rate!),
                        _rp(a.absorbed),
                        _rp(a.unused),
                      ],
                  ],
                  rightAlignedColumns: const {3, 4, 5, 6},
                  fontBundle: fontBundle,
                ),
              ],
              pw.SizedBox(height: 16),
            ]);
          }

          widgets.add(
            _sectionTitle(
              '2. Daftar Snapshot HPP & Harga Jual (${snapshots.length} menu)',
              fontBundle,
            ),
          );
          widgets.add(pw.SizedBox(height: 6));

          if (snapshots.isEmpty) {
            widgets.add(
              pw.Text(
                'Belum ada snapshot HPP yang disimpan untuk periode ini.',
                style: pw.TextStyle(fontSize: 10, color: _muted),
              ),
            );
          } else {
            widgets.add(
              _dataTable(
                headers: const [
                  'Menu',
                  'Bahan',
                  'Tenaga',
                  'Overhead',
                  'HPP / Unit',
                  'Metode',
                  'Harga Jual',
                  'Laba',
                ],
                rows: [
                  for (final r in snapshots)
                    [
                      r.productName,
                      _rp(r.materialCost),
                      _rp(r.laborCost),
                      _rp(r.overheadCost),
                      _rp(r.unitCost),
                      '${r.pricingMethod.label} ${_num(r.pricingPercent, digits: 1)}%',
                      _rp(r.suggestedPrice),
                      _rp(r.profitPerUnit),
                    ],
                ],
                rightAlignedColumns: const {1, 2, 3, 4, 6, 7},
                fontBundle: fontBundle,
              ),
            );
          }

          if ((expenseSummary != null && !expenseSummary.isEmpty) ||
              expenses.isNotEmpty) {
            widgets.addAll([
              pw.SizedBox(height: 16),
              _sectionTitle(
                '3. Ringkasan & Daftar Pengeluaran Operasional (${expenses.length} transaksi)',
                fontBundle,
              ),
              pw.SizedBox(height: 6),
            ]);
            if (expenseSummary != null && !expenseSummary.isEmpty) {
              widgets.add(
                _kvTable([
                  ['Total pengeluaran periode', _rp(expenseSummary.totalAll)],
                  ['Kas keluar', _rp(expenseSummary.totalCash)],
                  ['Non-kas (penyusutan)', _rp(expenseSummary.totalNonCash)],
                  [
                    'Bahan baku & kemasan (non-ABC)',
                    _rp(expenseSummary.directMaterialTotal),
                  ],
                  [
                    'Tenaga kerja produksi (ABC)',
                    _rp(expenseSummary.abcLaborTotal),
                  ],
                  [
                    'Overhead produksi (ABC)',
                    _rp(expenseSummary.abcOverheadTotal),
                  ],
                  [
                    'Biaya operasional non-HPP',
                    _rp(expenseSummary.periodExpenseTotal),
                  ],
                  [
                    'Pengeluaran tak terduga',
                    _rp(expenseSummary.unexpectedExpenseTotal),
                  ],
                  if (fullReconciliation != null)
                    [
                      'Selisih sinkronisasi ABC (sync gap)',
                      _rp(fullReconciliation.syncGap),
                    ],
                  if (fullReconciliation != null)
                    [
                      'Konsumsi teoritis resep vs invoice',
                      '${_rp(fullReconciliation.theoreticalRecipeMaterial)} '
                          '(selisih ${_rp(fullReconciliation.materialPurchaseVariance)})',
                    ],
                ], fontBundle),
              );
            }
            if (expenses.isNotEmpty) {
              widgets.addAll([
                pw.SizedBox(height: 10),
                _dataTable(
                  headers: const [
                    'Tanggal',
                    'Transaksi',
                    'Kategori',
                    'Klasifikasi',
                    'Metode',
                    'Status',
                    'Nominal',
                  ],
                  rows: [
                    for (final e in expenses)
                      [
                        formatDateIndonesian(e.transactionDate),
                        e.name,
                        e.categoryName ?? '-',
                        e.classification.shortLabel,
                        e.paymentMethod.label,
                        e.isEstimate ? 'Estimasi' : 'Aktual',
                        _rp(e.amount),
                      ],
                  ],
                  rightAlignedColumns: const {6},
                  fontBundle: fontBundle,
                ),
              ]);
            }
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  /// Builds a multi-page A4 Single Snapshot Detail PDF for one immutable [CalculationRecord].
  static Future<Uint8List> buildSingleSnapshotPdf({
    required String workspaceName,
    required CalculationRecord record,
    String dataStatusLabel = 'Snapshot Permanen Server',
    DateTime? generatedAt,
    PdfFontBundle? fonts,
  }) async {
    final fontBundle = fonts ?? await PdfFontBundle.loadBundled();
    final printedAt = generatedAt ?? DateTime.now();
    final doc = pw.Document(
      title: 'Rincian HPP ${record.productName} (${formatPeriodIndonesian(record.period)})',
      author: workspaceName,
      theme: fontBundle.toPdfTheme(),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
        header: (context) => _pageHeader(
          title: 'Lembar Rincian HPP',
          subtitle: '$workspaceName  ·  ${record.productName}',
          rightMeta: 'Dicetak ${formatTimestampIndonesian(printedAt)}',
          fontBundle: fontBundle,
        ),
        footer: (context) => _pageFooter(context, dataStatusLabel),
        build: (context) {
          final widgets = <pw.Widget>[
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: _surface,
                border: pw.Border.all(color: _line),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _metricBox('HPP PER UNIT', _rp(record.unitCost), _ink, fontBundle),
                  _metricBox(
                    'HARGA JUAL DISARANKAN',
                    _rp(record.suggestedPrice),
                    _accent,
                    fontBundle,
                  ),
                  _metricBox(
                    'ESTIMASI LABA / UNIT',
                    '${_rp(record.profitPerUnit)} (${_num(record.actualMarginPct, digits: 1)}%)',
                    _ink,
                    fontBundle,
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
            _sectionTitle('1. Informasi Snapshot', fontBundle),
            pw.SizedBox(height: 6),
            _kvTable([
              ['Menu', record.productName],
              ['Periode akuntansi', formatPeriodIndonesian(record.period)],
              ['Waktu simpan', formatTimestampIndonesian(record.calculatedAt)],
              ['Mode kapasitas', record.capacityMode.label],
              ['Hasil per batch', '${_num(record.yieldQty)} unit'],
              [
                'Metode harga',
                '${record.pricingMethod.label} ${_num(record.pricingPercent, digits: 2)}%',
              ],
              ['Kelipatan pembulatan', _rp(Decimal.fromInt(record.roundingStep))],
              ['Versi rumus', 'v${record.formulaVersion}'],
            ], fontBundle),
            pw.SizedBox(height: 14),
            _sectionTitle('2. Komponen Biaya per Batch', fontBundle),
            pw.SizedBox(height: 6),
            _kvTable([
              ['Bahan baku', _rp(record.materialCost)],
              ['Tenaga kerja', _rp(record.laborCost)],
              ['Overhead', _rp(record.overheadCost)],
              ['Total biaya batch', _rp(record.totalCost)],
            ], fontBundle),
          ];

          if (record.ingredients.isNotEmpty) {
            widgets.addAll([
              pw.SizedBox(height: 14),
              _sectionTitle('3. Rincian Bahan Baku', fontBundle),
              pw.SizedBox(height: 6),
              _dataTable(
                headers: const [
                  'Bahan Baku',
                  'Takaran',
                  'Susut',
                  'Harga Satuan',
                  'Biaya',
                ],
                rows: [
                  for (final ing in record.ingredients)
                    [
                      ing.ingredient,
                      '${_num(ing.qtyBase, digits: 4)} ${ing.unit}',
                      '${_num(ing.wastePct * Decimal.fromInt(100), digits: 2)}%',
                      'Rp${_num(ing.unitCost, digits: 4)}/${ing.unit}',
                      _rp(ing.cost),
                    ],
                ],
                rightAlignedColumns: const {1, 2, 3, 4},
                fontBundle: fontBundle,
              ),
            ]);
          }

          if (record.activities.isNotEmpty) {
            widgets.addAll([
              pw.SizedBox(height: 14),
              _sectionTitle('4. Rincian Aktivitas ABC (Tenaga Kerja & Overhead)', fontBundle),
              pw.SizedBox(height: 6),
              _dataTable(
                headers: const [
                  'Aktivitas',
                  'Kelas',
                  'Driver',
                  'Tarif',
                  'Pemakaian',
                  'Biaya',
                ],
                rows: [
                  for (final act in record.activities)
                    [
                      act.activity,
                      act.isLabor ? 'Tenaga Kerja' : 'Overhead',
                      act.driver,
                      'Rp${_num(act.rate, digits: 2)}',
                      _num(act.usagePerBatch, digits: 4),
                      _rp(act.cost),
                    ],
                ],
                rightAlignedColumns: const {3, 4, 5},
                fontBundle: fontBundle,
              ),
            ]);
          }

          if (record.warnings.isNotEmpty) {
            widgets.addAll([
              pw.SizedBox(height: 14),
              _sectionTitle('Catatan & Peringatan Server', fontBundle),
              pw.SizedBox(height: 4),
              for (final w in record.warnings)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: _statusBanner(w, isEstimate: true),
                ),
            ]);
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _pageHeader({
    required String title,
    required String subtitle,
    required String rightMeta,
    required PdfFontBundle fontBundle,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _accent, width: 1.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'ALLAMANDA HPP',
                style: pw.TextStyle(
                  font: fontBundle.semiBold,
                  fontSize: 8,
                  color: _accent,
                  letterSpacing: 1.2,
                ),
              ),
              pw.Text(
                title,
                style: pw.TextStyle(
                  font: fontBundle.semiBold,
                  fontSize: 16,
                  color: _ink,
                ),
              ),
              pw.Text(
                subtitle,
                style: pw.TextStyle(fontSize: 9.5, color: _muted),
              ),
            ],
          ),
          pw.Text(
            rightMeta,
            style: pw.TextStyle(fontSize: 8.5, color: _muted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pageFooter(pw.Context context, String statusLabel) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.7)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Allamanda Kopi Bintaro  ·  $statusLabel',
            style: pw.TextStyle(fontSize: 8, color: _muted),
          ),
          pw.Text(
            'Halaman ${context.pageNumber} dari ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: _muted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionTitle(String text, PdfFontBundle fontBundle) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        font: fontBundle.semiBold,
        fontSize: 11,
        color: _ink,
      ),
    );
  }

  static pw.Widget _statusBanner(String text, {required bool isEstimate}) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: pw.BoxDecoration(
        color: isEstimate ? _warnBg : _surface,
        border: pw.Border.all(color: _line),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8.5,
          color: isEstimate ? _warnText : _ink,
        ),
      ),
    );
  }

  static pw.Widget _metricBox(
    String label,
    String value,
    PdfColor valueColor,
    PdfFontBundle fontBundle,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: fontBundle.medium,
            fontSize: 7.5,
            color: _muted,
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: fontBundle.semiBold,
            fontSize: 13,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  static pw.Widget _kvTable(List<List<String>> rows, PdfFontBundle fontBundle) {
    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
        bottom: pw.BorderSide(color: _line, width: 0.5),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(2),
        1: pw.FlexColumnWidth(3),
      },
      children: [
        for (final row in rows)
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: pw.Text(
                  row[0],
                  style: pw.TextStyle(fontSize: 9, color: _muted),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: pw.Text(
                  row[1],
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    font: fontBundle.medium,
                    fontSize: 9,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  static pw.Widget _dataTable({
    required List<String> headers,
    required List<List<String>> rows,
    required Set<int> rightAlignedColumns,
    required PdfFontBundle fontBundle,
  }) {
    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.5),
        bottom: pw.BorderSide(color: _line, width: 0.8),
      ),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _surface),
          children: [
            for (var c = 0; c < headers.length; c++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: pw.Text(
                  headers[c],
                  textAlign: rightAlignedColumns.contains(c)
                      ? pw.TextAlign.right
                      : pw.TextAlign.left,
                  style: pw.TextStyle(
                    font: fontBundle.semiBold,
                    fontSize: 8,
                    color: _ink,
                  ),
                ),
              ),
          ],
        ),
        for (final row in rows)
          pw.TableRow(
            children: [
              for (var c = 0; c < row.length; c++)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: 4,
                  ),
                  child: pw.Text(
                    row[c],
                    textAlign: rightAlignedColumns.contains(c)
                        ? pw.TextAlign.right
                        : pw.TextAlign.left,
                    style: pw.TextStyle(fontSize: 8, color: _ink),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
