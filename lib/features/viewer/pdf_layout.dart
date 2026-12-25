import 'package:sheetviewer_core/sheetviewer_core.dart';

import 'grid_layout.dart';

const double pdfWidth = 842; // A4 landscape, in points.
const double pdfHeight = 595;
const double pdfMargin = 28;
const int maxPdfPages = 100;

/// Splits a sheet into pages of positioned cells for [FileBridge.renderPdf].
///
/// Columns that do not fit are shrunk up to half size, then continued on
/// further pages. At most [maxPdfPages] pages are produced.
Map<String, Object?> layoutPdf(GridLayout layout, DateSystem dateSystem) {
  final sheet = layout.sheet;
  final rows = sheet.rowCount;
  final columns = sheet.columnCount;
  const width = pdfWidth - pdfMargin * 2;
  const height = pdfHeight - pdfMargin * 2;
  final total = layout.columnStarts[columns];
  final scale = total <= 0 ? 0.75 : (width / total).clamp(0.5, 0.75);

  List<(int, int)> split(List<double> starts, int count, double space) {
    final parts = <(int, int)>[];
    var first = 0;
    while (first < count && parts.length < maxPdfPages) {
      var end = first + 1;
      while (end < count && starts[end + 1] - starts[first] <= space) {
        end++;
      }
      parts.add((first, end));
      first = end;
    }
    return parts;
  }

  final rowParts = split(layout.rowStarts, rows, height / scale);
  final columnParts = split(layout.columnStarts, columns, width / scale);
  final pages = <List<Object?>>[];
  var truncated =
      (rowParts.isNotEmpty && rowParts.last.$2 < rows) ||
      (columnParts.isNotEmpty && columnParts.last.$2 < columns);
  for (final (top, bottom) in rowParts) {
    for (final (left, right) in columnParts) {
      if (pages.length == maxPdfPages) {
        truncated = true;
        break;
      }
      final cells = <Map<String, Object?>>[];
      void add(int r, int c, int lastRow, int lastColumn, Cell? cell) {
        final x = layout.columnStarts[c] - layout.columnStarts[left];
        final y = layout.rowStarts[r] - layout.rowStarts[top];
        final w = layout.columnStarts[lastColumn + 1] - layout.columnStarts[c];
        final h = layout.rowStarts[lastRow + 1] - layout.rowStarts[r];
        if (w <= 0 || h <= 0) return;
        final style = cell?.style ?? const CellStyle();
        cells.add({
          'x': pdfMargin + x * scale,
          'y': pdfMargin + y * scale,
          'w': (w * scale).clamp(0, width).toDouble(),
          'h': (h * scale).clamp(0, height).toDouble(),
          'text': cell?.displayText(dateSystem) ?? '',
          'bold': style.bold,
          'fill': style.fillColor,
          'color': style.textColor,
          'align': switch (style.horizontal) {
            HorizontalAlignment.center => 1,
            HorizontalAlignment.right => 2,
            HorizontalAlignment.general when cell?.type == CellType.number => 2,
            _ => 0,
          },
        });
      }

      final merges = [
        for (final m in sheet.merges)
          if (m.start.row < bottom &&
              m.end.row >= top &&
              m.start.column < right &&
              m.end.column >= left)
            m,
      ];
      for (var r = top; r < bottom; r++) {
        for (var c = left; c < right; c++) {
          if (merges.any((m) => m.contains(CellRef(r, c)))) continue;
          add(r, c, r, c, sheet.cell(r, c));
        }
      }
      for (final m in merges) {
        add(
          m.start.row < top ? top : m.start.row,
          m.start.column < left ? left : m.start.column,
          m.end.row >= bottom ? bottom - 1 : m.end.row,
          m.end.column >= right ? right - 1 : m.end.column,
          sheet.cell(m.start.row, m.start.column),
        );
      }
      pages.add(cells);
    }
  }
  return {
    'width': pdfWidth,
    'height': pdfHeight,
    'fontSize': 13 * scale,
    'pages': pages.isEmpty ? [<Object?>[]] : pages,
    'truncated': truncated,
  };
}
