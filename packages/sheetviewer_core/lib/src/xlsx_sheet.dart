import 'package:xml/xml_events.dart';

import 'cell.dart';
import 'cell_ref.dart';
import 'date_system.dart';
import 'errors.dart';
import 'limits.dart';
import 'sheet.dart';
import 'style.dart';
import 'xlsx_strings.dart';
import 'xlsx_xml.dart';

const _corrupt = SheetException(SheetError.corrupt, 'Damaged worksheet');
const _tooLarge = SheetException(SheetError.tooLarge, 'Worksheet too large');

/// Builds a [Sheet] from the events of a worksheet part.
Sheet readWorksheet(
  String name,
  Iterable<XmlEvent> events, {
  required List<String> strings,
  required List<CellStyle> styles,
  required DateSystem dateSystem,
  required OpenLimits limits,
}) {
  final rows = <int, Map<int, Cell>>{};
  final merges = <CellRange>[];
  final widths = <int, double>{};
  final heights = <int, double>{};
  var frozenRows = 0, frozenColumns = 0;
  var cells = 0, widthWrites = 0, row = -1, column = -1;
  var views = 0;

  // State of the cell being read.
  CellRef? ref;
  String? type, formula;
  var style = const CellStyle();
  final value = StringBuffer();
  final inline = RichTextCollector();
  var hasValue = false, inValue = false, inFormula = false, inInline = false;

  void finish() {
    final position = ref!;
    ref = null;
    final Cell cell;
    final raw = value.toString();
    if (type == 'inlineStr') {
      cell = Cell.text(inline.take(), style: style, formula: formula);
    } else if (!hasValue) {
      if (formula == null && style == const CellStyle()) return;
      cell = Cell.empty(style: style, formula: formula);
    } else {
      cell = _typedCell(type, raw, strings, style, formula, dateSystem);
    }
    if (++cells > limits.maxCells) throw _tooLarge;
    (rows[position.row] ??= {})[position.column] = cell;
  }

  double? number(XmlStartElementEvent e, String key) {
    final result = double.tryParse(attribute(e, key) ?? '');
    return result != null && result.isFinite && result >= 0 ? result : null;
  }

  bool isTrue(XmlStartElementEvent e, String key) =>
      const ['1', 'true'].contains(attribute(e, key));

  try {
    for (final event in events) {
      if (inInline) inline.add(event);
      if (event is XmlStartElementEvent) {
        switch (localName(event.name)) {
          case 'sheetView':
            views++;
          case 'pane' when views == 1:
            if (const [
              'frozen',
              'frozenSplit',
            ].contains(attribute(event, 'state'))) {
              frozenColumns = (number(event, 'xSplit') ?? 0).toInt();
              frozenRows = (number(event, 'ySplit') ?? 0).toInt();
            }
          case 'col':
            final from = int.tryParse(attribute(event, 'min') ?? '') ?? 0;
            final to = int.tryParse(attribute(event, 'max') ?? '') ?? 0;
            final width =
                isTrue(event, 'hidden') ? 0.0 : number(event, 'width');
            if (width == null || from < 1 || to > maxColumnCount) continue;
            for (var c = from; c <= to; c++) {
              if (++widthWrites > 4 * maxColumnCount) throw _tooLarge;
              widths[c - 1] = width;
            }
          case 'row':
            final r = attribute(event, 'r');
            row = r == null ? row + 1 : (int.tryParse(r) ?? 0) - 1;
            if (row < 0 || row >= maxRowCount) throw _corrupt;
            column = -1;
            final height = isTrue(event, 'hidden') ? 0.0 : number(event, 'ht');
            if (height != null) heights[row] = height;
          case 'c':
            final r = attribute(event, 'r');
            final position = r == null
                ? CellRef(row < 0 ? 0 : row, column + 1)
                : CellRef.parse(r);
            if (position.column >= maxColumnCount) throw _corrupt;
            column = position.column;
            ref = position;
            type = attribute(event, 't');
            final s = int.tryParse(attribute(event, 's') ?? '') ?? 0;
            style = s >= 0 && s < styles.length ? styles[s] : const CellStyle();
            formula = null;
            value.clear();
            hasValue = false;
            if (event.isSelfClosing) finish();
          case 'v' when ref != null:
            hasValue = true;
            inValue = !event.isSelfClosing;
          case 'f' when ref != null:
            // Followers of a shared formula carry no text of their own.
            inFormula = !event.isSelfClosing;
          case 'is' when ref != null:
            inInline = !event.isSelfClosing;
          case 'mergeCell':
            final range = attribute(event, 'ref');
            if (range == null) continue;
            if (merges.length >= 100000) throw _tooLarge;
            merges.add(CellRange.parse(range));
        }
      } else if (event is XmlEndElementEvent) {
        switch (localName(event.name)) {
          case 'v':
            inValue = false;
          case 'f':
            inFormula = false;
          case 'is':
            inInline = false;
          case 'c' when ref != null:
            finish();
        }
      } else if (event is XmlTextEvent || event is XmlCDATAEvent) {
        final text = event is XmlTextEvent
            ? event.value
            : (event as XmlCDATAEvent).value;
        if (inValue) value.write(text);
        if (inFormula) formula = '${formula ?? ''}$text';
      }
    }
  } on SheetException {
    rethrow;
  } on FormatException {
    throw _corrupt;
  }
  return Sheet(
    name: name,
    rows: rows,
    merges: merges,
    columnWidths: widths,
    rowHeights: heights,
    frozenRows: frozenRows,
    frozenColumns: frozenColumns,
  );
}

Cell _typedCell(
  String? type,
  String raw,
  List<String> strings,
  CellStyle style,
  String? formula,
  DateSystem dateSystem,
) {
  switch (type) {
    case 's':
      final index = int.tryParse(raw.trim());
      if (index == null || index < 0 || index >= strings.length) {
        throw _corrupt;
      }
      return Cell.text(strings[index], style: style, formula: formula);
    case 'str':
      return Cell.text(raw, style: style, formula: formula);
    case 'b':
      return Cell.boolean(raw.trim() == '1', style: style, formula: formula);
    case 'e':
      return Cell.error(raw, style: style, formula: formula);
    case 'd':
      // ISO 8601 dates are converted to serials so formats apply to them.
      final date = DateTime.tryParse('${raw}Z') ?? DateTime.tryParse(raw);
      if (date == null) throw _corrupt;
      final epoch = dateSystem == DateSystem.excel1900
          ? DateTime.utc(1899, 12, 30)
          : DateTime.utc(1904, 1, 1);
      var serial = date.difference(epoch).inMilliseconds / 86400000;
      if (dateSystem == DateSystem.excel1900 && serial < 61) serial -= 1;
      return Cell.number(serial, style: style, formula: formula);
    default:
      final number = num.tryParse(raw.trim());
      if (number == null || !number.isFinite) throw _corrupt;
      return Cell.number(number, style: style, formula: formula);
  }
}
