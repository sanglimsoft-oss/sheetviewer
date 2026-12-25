import 'cell_ref.dart';
import 'sheet.dart';
import 'workbook.dart';

/// A cell whose shown text matched a query.
typedef SearchHit = ({int sheetIndex, CellRef ref, String text});

/// Searches every sheet for [query], ignoring case.
///
/// Results are produced lazily, so sheets are parsed only as far as the caller
/// iterates. Sheets that were not cached are not kept.
Iterable<SearchHit> searchWorkbook(
  Workbook workbook,
  String query, {
  bool includeHidden = true,
}) sync* {
  if (query.isEmpty) return;
  final needle = query.toLowerCase();
  for (var i = 0; i < workbook.sheets.length; i++) {
    if (!includeHidden &&
        workbook.sheets[i].visibility != SheetVisibility.visible) {
      continue;
    }
    final sheet = workbook.peek(i);
    for (final row in sheet.rows.entries) {
      for (final cell in row.value.entries) {
        final text = cell.value.displayText(workbook.dateSystem);
        if (text.toLowerCase().contains(needle)) {
          yield (sheetIndex: i, ref: CellRef(row.key, cell.key), text: text);
        }
      }
    }
  }
}
