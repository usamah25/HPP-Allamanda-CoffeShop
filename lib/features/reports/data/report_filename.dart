import 'package:allamanda_hpp/core/period/period_provider.dart';

/// Sanitizes an arbitrary workspace or menu name into a safe cross-platform filename segment.
///
/// Removes path separators, traversal dots, control characters, and collapses whitespace to `_`.
String sanitizeFilenameSegment(String input, {int maxLength = 40}) {
  final stripped = input
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), ' ')
      .replaceAll('..', '')
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]+'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');
  if (stripped.isEmpty) return 'Laporan';
  if (stripped.length <= maxLength) return stripped;
  return stripped.substring(0, maxLength).replaceAll(RegExp(r'_+$'), '');
}

/// Builds a sanitized filename for a Period Report (`PDF` or `Excel`).
String buildPeriodReportFilename({
  required String workspaceName,
  required DateTime period,
  required String extension,
}) {
  final ws = sanitizeFilenameSegment(workspaceName);
  final ym = formatPeriodSql(period).substring(0, 7); // YYYY-MM
  final ext = extension.replaceAll('.', '').toLowerCase();
  return 'Laporan_HPP_${ws}_$ym.$ext';
}

/// Builds a sanitized filename for a Single Snapshot HPP Sheet (`PDF` or `Excel`).
String buildSingleSnapshotFilename({
  required String productName,
  required DateTime period,
  required String extension,
}) {
  final prod = sanitizeFilenameSegment(productName);
  final ym = formatPeriodSql(period).substring(0, 7);
  final ext = extension.replaceAll('.', '').toLowerCase();
  return 'Rincian_HPP_${prod}_$ym.$ext';
}
