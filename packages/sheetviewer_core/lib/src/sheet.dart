import 'dart:collection';

import 'cell.dart';
import 'cell_ref.dart';
import 'json.dart';

/// Whether a sheet tab is shown.
enum SheetVisibility {
  /// Shown.
  visible,

  /// Hidden, but the user can unhide it.
  hidden,

  /// Hidden from the unhide dialog.
  veryHidden,
}

/// Name and visibility of a sheet, available without parsing its cells.
final class SheetInfo {
  /// Creates sheet metadata.
  const SheetInfo(this.name, {this.visibility = SheetVisibility.visible});

  /// Reads metadata written by [toJson].
  factory SheetInfo.fromJson(Map<String, Object?> json) {
    checkVersion(json);
    return SheetInfo(
      required<String>(json, 'name'),
      visibility: enumByName(
        SheetVisibility.values,
        optional<String>(json, 'visibility') ?? 'visible',
      ),
    );
  }

  /// Tab name.
  final String name;

  /// Tab visibility.
  final SheetVisibility visibility;

  /// Returns a copy with the given fields replaced.
  SheetInfo copyWith({String? name, SheetVisibility? visibility}) => SheetInfo(
        name ?? this.name,
        visibility: visibility ?? this.visibility,
      );

  /// Serializes the metadata.
  Map<String, Object?> toJson() => {
        'version': 1,
        'name': name,
        'visibility': visibility.name,
      };
}

/// An immutable sparse grid with its layout. Indexes are zero based.
final class Sheet {
  /// Creates a sheet, copying the given collections.
  Sheet({
    required this.name,
    Map<int, Map<int, Cell>> rows = const {},
    List<CellRange> merges = const [],
    Map<int, double> columnWidths = const {},
    Map<int, double> rowHeights = const {},
    this.frozenRows = 0,
    this.frozenColumns = 0,
  })  : rows = UnmodifiableMapView(
          SplayTreeMap<int, Map<int, Cell>>.of({
            for (final e in rows.entries)
              e.key: UnmodifiableMapView(
                SplayTreeMap<int, Cell>.of(e.value),
              ),
          }),
        ),
        merges = List.unmodifiable(merges),
        columnWidths = Map.unmodifiable(columnWidths),
        rowHeights = Map.unmodifiable(rowHeights);

  /// Reads a sheet written by [toJson].
  factory Sheet.fromJson(Map<String, Object?> json) {
    checkVersion(json);
    final rows = <int, Map<int, Cell>>{};
    for (final item in optional<List<Object?>>(json, 'cells') ?? const []) {
      final cell = asObject(item);
      final ref = CellRef.parse(required<String>(cell, 'ref'));
      (rows[ref.row] ??= {})[ref.column] = Cell.fromJson(cell);
    }
    Map<int, double> sizes(String key) => {
          for (final e
              in (optional<Map<String, Object?>>(json, key) ?? const {})
                  .entries)
            int.parse(e.key): e.value is num
                ? (e.value! as num).toDouble()
                : throw FormatException('Bad size in "$key"'),
        };
    return Sheet(
      name: required<String>(json, 'name'),
      rows: rows,
      merges: [
        for (final m in optional<List<Object?>>(json, 'merges') ?? const [])
          CellRange.fromJson(m),
      ],
      columnWidths: sizes('columnWidths'),
      rowHeights: sizes('rowHeights'),
      frozenRows: optional<int>(json, 'frozenRows') ?? 0,
      frozenColumns: optional<int>(json, 'frozenColumns') ?? 0,
    );
  }

  /// Tab name.
  final String name;

  /// Stored cells by row, then column, both in ascending order.
  final Map<int, Map<int, Cell>> rows;

  /// Merged areas.
  final List<CellRange> merges;

  /// Column widths in characters; 0 means hidden.
  final Map<int, double> columnWidths;

  /// Row heights in points; 0 means hidden.
  final Map<int, double> rowHeights;

  /// Number of rows frozen at the top.
  final int frozenRows;

  /// Number of columns frozen at the left.
  final int frozenColumns;

  /// One past the last stored row.
  late final int rowCount = rows.isEmpty ? 0 : rows.keys.last + 1;

  /// One past the last stored column.
  late final int columnCount = rows.values.fold(
    0,
    (max, row) =>
        row.isNotEmpty && row.keys.last + 1 > max ? row.keys.last + 1 : max,
  );

  /// The cell at the position, or null if nothing is stored there.
  Cell? cell(int row, int column) => rows[row]?[column];

  /// Returns a copy with the given fields replaced.
  Sheet copyWith({
    String? name,
    Map<int, Map<int, Cell>>? rows,
    List<CellRange>? merges,
    Map<int, double>? columnWidths,
    Map<int, double>? rowHeights,
    int? frozenRows,
    int? frozenColumns,
  }) =>
      Sheet(
        name: name ?? this.name,
        rows: rows ?? this.rows,
        merges: merges ?? this.merges,
        columnWidths: columnWidths ?? this.columnWidths,
        rowHeights: rowHeights ?? this.rowHeights,
        frozenRows: frozenRows ?? this.frozenRows,
        frozenColumns: frozenColumns ?? this.frozenColumns,
      );

  /// Serializes the sheet.
  Map<String, Object?> toJson() => {
        'version': 1,
        'name': name,
        'cells': [
          for (final row in rows.entries)
            for (final c in row.value.entries)
              {'ref': CellRef(row.key, c.key).toString(), ...c.value.toJson()},
        ],
        'merges': [for (final m in merges) m.toJson()],
        'columnWidths': {
          for (final e in columnWidths.entries) '${e.key}': e.value,
        },
        'rowHeights': {for (final e in rowHeights.entries) '${e.key}': e.value},
        'frozenRows': frozenRows,
        'frozenColumns': frozenColumns,
      };
}
