import 'json.dart';

/// Number of rows in an XLSX sheet.
const int maxRowCount = 1048576;

/// Number of columns in an XLSX sheet.
const int maxColumnCount = 16384;

/// Returns the letters of a zero-based column index (`0` is `A`).
String columnName(int index) {
  if (index < 0) throw RangeError.value(index, 'index');
  var n = index + 1;
  var name = '';
  while (n > 0) {
    n--;
    name = String.fromCharCode(65 + n % 26) + name;
    n ~/= 26;
  }
  return name;
}

/// A zero-based cell position.
final class CellRef {
  /// Creates a position from zero-based indexes.
  const CellRef(this.row, this.column);

  /// Parses an A1 reference such as `B3` or `$B$3`.
  factory CellRef.parse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) throw FormatException('Bad cell reference "$text"');
    var column = 0;
    for (final unit in match[1]!.toUpperCase().codeUnits) {
      column = column * 26 + unit - 64;
    }
    final row = int.parse(match[2]!);
    if (row < 1 || row > maxRowCount || column > maxColumnCount) {
      throw FormatException('Cell reference out of range "$text"');
    }
    return CellRef(row - 1, column - 1);
  }

  static final _pattern = RegExp(r'^\$?([A-Za-z]{1,3})\$?([0-9]{1,7})$');

  /// Zero-based row index.
  final int row;

  /// Zero-based column index.
  final int column;

  @override
  String toString() => '${columnName(column)}${row + 1}';

  @override
  bool operator ==(Object other) =>
      other is CellRef && other.row == row && other.column == column;

  @override
  int get hashCode => Object.hash(row, column);
}

/// An inclusive rectangle of cells, used for merged areas.
final class CellRange {
  /// Creates a range; [start] must not be below or right of [end].
  CellRange(this.start, this.end) {
    if (start.row > end.row || start.column > end.column) {
      throw const FormatException('Inverted cell range');
    }
  }

  /// Parses `A1:C3` or a single reference.
  factory CellRange.parse(String text) {
    final parts = text.split(':');
    if (parts.length > 2) throw FormatException('Bad cell range "$text"');
    return CellRange(CellRef.parse(parts.first), CellRef.parse(parts.last));
  }

  /// Reads a range written by [toJson].
  factory CellRange.fromJson(Object? json) => json is String
      ? CellRange.parse(json)
      : CellRange.parse(required<String>(asObject(json), 'ref'));

  /// Top-left cell.
  final CellRef start;

  /// Bottom-right cell.
  final CellRef end;

  /// Whether [ref] lies inside the range.
  bool contains(CellRef ref) =>
      ref.row >= start.row &&
      ref.row <= end.row &&
      ref.column >= start.column &&
      ref.column <= end.column;

  /// Serializes to the A1 form.
  String toJson() => toString();

  @override
  String toString() => '$start:$end';

  @override
  bool operator ==(Object other) =>
      other is CellRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
