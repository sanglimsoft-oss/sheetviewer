import 'date_system.dart';
import 'sheet.dart';

/// Estimates column widths, in characters, from the shown text.
///
/// Only the first [sampleRows] stored rows are measured. East Asian wide
/// characters count double, and cells merged across columns are ignored.
Map<int, double> estimateColumnWidths(
  Sheet sheet, {
  DateSystem dateSystem = DateSystem.excel1900,
  int sampleRows = 200,
  double minWidth = 8,
  double maxWidth = 60,
}) {
  final widest = <int, double>{};
  final spanning =
      sheet.merges.where((m) => m.start.column != m.end.column).toList();
  for (final row in sheet.rows.entries.take(sampleRows)) {
    for (final entry in row.value.entries) {
      if (spanning.any(
        (m) =>
            row.key >= m.start.row &&
            row.key <= m.end.row &&
            entry.key >= m.start.column &&
            entry.key <= m.end.column,
      )) {
        continue;
      }
      final cell = entry.value;
      var width = 0.0;
      for (final line in cell.displayText(dateSystem).split('\n')) {
        final length = line.runes.fold(0, (n, r) => n + (_isWide(r) ? 2 : 1));
        if (length > width) width = length.toDouble();
      }
      if (cell.style.bold) width *= 1.1;
      if (width > (widest[entry.key] ?? 0)) widest[entry.key] = width;
    }
  }
  return {
    for (final e in widest.entries)
      e.key: (e.value + 2).clamp(minWidth, maxWidth).toDouble(),
  };
}

bool _isWide(int rune) =>
    rune >= 0x1100 && rune <= 0x115f ||
    rune >= 0x2e80 && rune <= 0xa4cf ||
    rune >= 0xac00 && rune <= 0xd7a3 ||
    rune >= 0xf900 && rune <= 0xfaff ||
    rune >= 0xfe30 && rune <= 0xfe4f ||
    rune >= 0xff00 && rune <= 0xff60 ||
    rune >= 0xffe0 && rune <= 0xffe6 ||
    rune >= 0x1f300 && rune <= 0x1faff ||
    rune >= 0x20000 && rune <= 0x3fffd;
