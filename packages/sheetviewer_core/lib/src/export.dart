import 'date_system.dart';
import 'errors.dart';
import 'sheet.dart';

/// Writes a sheet as delimited text with CRLF line ends.
///
/// Values are written as shown on screen. With [escapeFormulas], text that a
/// spreadsheet would execute is prefixed with `'`. Output longer than
/// [maxLength] throws a [SheetException].
String exportCsv(
  Sheet sheet, {
  String delimiter = ',',
  DateSystem dateSystem = DateSystem.excel1900,
  bool escapeFormulas = false,
  int maxLength = 64 * 1024 * 1024,
}) {
  if (delimiter.length != 1 || '"\r\n'.contains(delimiter)) {
    throw ArgumentError.value(delimiter, 'delimiter');
  }
  final out = StringBuffer();
  final columns = sheet.columnCount;
  for (var r = 0; r < sheet.rowCount; r++) {
    final row = sheet.rows[r];
    for (var c = 0; c < columns; c++) {
      if (c > 0) out.write(delimiter);
      final cell = row?[c];
      if (cell == null) continue;
      var text = cell.displayText(dateSystem);
      if (escapeFormulas &&
          cell.value is String &&
          text.startsWith(RegExp(r'[=+\-@\t\r]'))) {
        text = "'$text";
      }
      final quote = text.contains(delimiter) ||
          text.contains(RegExp('["\r\n]')) ||
          text.startsWith(' ') ||
          text.endsWith(' ');
      out.write(quote ? '"${text.replaceAll('"', '""')}"' : text);
    }
    out.write('\r\n');
    if (out.length > maxLength) {
      throw const SheetException(SheetError.tooLarge, 'Export too large');
    }
  }
  return out.toString();
}
