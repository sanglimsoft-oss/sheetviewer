import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:sheetviewer_core/sheetviewer_core.dart';

const double rowHeaderPadding = 14;
const double columnHeaderHeight = 24;
const double defaultRowHeight = 24;
const double defaultColumnChars = 9;
const double _charWidth = 7.4;
const double _minColumns = 6;
const double _minRows = 20;

/// Pixel positions of the rows and columns of a sheet.
class GridLayout {
  GridLayout(
    this.sheet, {
    Map<int, double> fitted = const {},
    bool autoFit = false,
    int? frozenRows,
    int? frozenColumns,
  }) {
    var rows = max(sheet.rowCount, _minRows.toInt());
    var columns = max(sheet.columnCount, _minColumns.toInt());
    for (final merge in sheet.merges) {
      rows = max(rows, merge.end.row + 1);
      columns = max(columns, merge.end.column + 1);
    }
    columnStarts = Float64List(columns + 1);
    for (var c = 0; c < columns; c++) {
      final stored = sheet.columnWidths[c];
      final chars = stored == 0
          ? 0.0
          : (autoFit ? fitted[c] : stored ?? fitted[c]) ?? defaultColumnChars;
      columnStarts[c + 1] = columnStarts[c] + chars * _charWidth;
    }
    rowStarts = Float64List(rows + 1);
    for (var r = 0; r < rows; r++) {
      rowStarts[r + 1] = rowStarts[r] + _rowHeight(r);
    }
    this.frozenRows = (frozenRows ?? sheet.frozenRows).clamp(0, rows);
    this.frozenColumns = (frozenColumns ?? sheet.frozenColumns).clamp(
      0,
      columns,
    );
    rowHeaderWidth = '$rows'.length * 8 + rowHeaderPadding;
  }

  final Sheet sheet;
  late final Float64List columnStarts;
  late final Float64List rowStarts;
  late final int frozenRows;
  late final int frozenColumns;
  late final double rowHeaderWidth;

  int get rowCount => rowStarts.length - 1;
  int get columnCount => columnStarts.length - 1;

  double _rowHeight(int row) {
    final stored = sheet.rowHeights[row];
    if (stored != null) return stored * 4 / 3;
    var lines = 1;
    for (final cell in sheet.rows[row]?.values ?? const <Cell>[]) {
      final value = cell.value;
      if (cell.style.wrap && value is String && value.contains('\n')) {
        lines = max(lines, min(5, value.split('\n').length));
      }
    }
    return lines == 1 ? defaultRowHeight : lines * 17 + 6;
  }

  /// The last index whose start is not after [position].
  static int indexAt(Float64List starts, double position) {
    var low = 0;
    var high = starts.length - 2;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (starts[mid] <= position) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  /// Frozen size that is actually pinned: at most 60% of the body, so the
  /// rest of the sheet can always be scrolled.
  static int _pinned(Float64List starts, int frozen, double body) {
    var count = frozen;
    while (count > 0 && starts[count] > body * 0.6) {
      count--;
    }
    return count;
  }

  int pinnedRows(Size view) =>
      _pinned(rowStarts, frozenRows, view.height - columnHeaderHeight);

  int pinnedColumns(Size view) =>
      _pinned(columnStarts, frozenColumns, view.width - rowHeaderWidth);

  /// Keeps a scroll offset inside the sheet for a view of the given size.
  Offset clampOffset(Offset offset, Size view) => Offset(
    offset.dx.clamp(
      0,
      max(0, columnStarts.last - (view.width - rowHeaderWidth)),
    ),
    offset.dy.clamp(
      0,
      max(0, rowStarts.last - (view.height - columnHeaderHeight)),
    ),
  );

  CellRange? mergeAt(CellRef ref) {
    for (final merge in sheet.merges) {
      if (merge.contains(ref)) return merge;
    }
    return null;
  }

  /// The cell under [point], or null on the headers or outside the sheet.
  CellRef? cellAt(Offset point, Offset offset, Size view) {
    var x = point.dx - rowHeaderWidth;
    var y = point.dy - columnHeaderHeight;
    if (x < 0 || y < 0) return null;
    if (x >= columnStarts[pinnedColumns(view)]) x += offset.dx;
    if (y >= rowStarts[pinnedRows(view)]) y += offset.dy;
    if (x >= columnStarts.last || y >= rowStarts.last) return null;
    final ref = CellRef(indexAt(rowStarts, y), indexAt(columnStarts, x));
    return mergeAt(ref)?.start ?? ref;
  }

  /// The offset that brings [ref] into the scrolling area.
  Offset reveal(CellRef ref, Offset offset, Size view) {
    double axis(
      Float64List starts,
      int index,
      int pinned,
      double current,
      double body,
    ) {
      if (index < pinned || index >= starts.length - 1) return current;
      final frozen = starts[pinned];
      final start = starts[index] - frozen;
      final end = starts[index + 1] - frozen;
      final visible = body - frozen;
      if (start >= current && end <= current + visible) return current;
      return start - max(0, (visible - (end - start)) / 3);
    }

    return clampOffset(
      Offset(
        axis(
          columnStarts,
          ref.column,
          pinnedColumns(view),
          offset.dx,
          view.width - rowHeaderWidth,
        ),
        axis(
          rowStarts,
          ref.row,
          pinnedRows(view),
          offset.dy,
          view.height - columnHeaderHeight,
        ),
      ),
      view,
    );
  }

  /// The first cell of the scrolling area.
  CellRef topLeft(Offset offset, Size view) => CellRef(
    indexAt(rowStarts, rowStarts[pinnedRows(view)] + offset.dy + 0.01),
    indexAt(columnStarts, columnStarts[pinnedColumns(view)] + offset.dx + 0.01),
  );

  /// The offset that puts [ref] at the top left of the scrolling area.
  Offset offsetFor(CellRef ref, Size view) => clampOffset(
    Offset(
      columnStarts[min(ref.column, columnCount)] -
          columnStarts[pinnedColumns(view)],
      rowStarts[min(ref.row, rowCount)] - rowStarts[pinnedRows(view)],
    ),
    view,
  );
}
