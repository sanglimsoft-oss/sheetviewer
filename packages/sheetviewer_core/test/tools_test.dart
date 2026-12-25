import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('searches all sheets, ignoring case', () {
    final book = XlsxWorkbook.open(
      xlsxOf(
        {
          'A': '<sheetData><row><c t="str"><v>Apple</v></c></row></sheetData>',
          'B': '<sheetData><row r="3"><c r="B3" t="str"><v>pineAPPLE</v></c>'
              '</row></sheetData>',
        },
        hidden: {'B'},
      ),
    );
    final hits = searchWorkbook(book, 'apple').toList();
    expect(hits.map((h) => '${h.sheetIndex}:${h.ref}'), ['0:A1', '1:B3']);
    expect(searchWorkbook(book, 'apple', includeHidden: false), hasLength(1));
    expect(searchWorkbook(book, ''), isEmpty);
  });

  test('exports CSV with quoting and gaps', () {
    final sheet = Sheet(
      name: 's',
      rows: {
        0: {0: const Cell.text('a,b'), 2: const Cell.number(3)},
        2: {0: const Cell.text('=1+1'), 1: const Cell.number(-2)},
      },
    );
    expect(exportCsv(sheet), '"a,b",,3\r\n,,\r\n=1+1,-2,\r\n');
    expect(
      exportCsv(sheet, escapeFormulas: true),
      '"a,b",,3\r\n,,\r\n\'=1+1,-2,\r\n',
    );
    expect(
      () => exportCsv(sheet, maxLength: 3),
      throwsSheet(SheetError.tooLarge),
    );
  });

  test('estimates column widths', () {
    final sheet = Sheet(
      name: 's',
      rows: {
        0: {
          0: const Cell.text('abcdefghij'),
          1: const Cell.text('한글한글한'),
          2: const Cell.text('x'),
          3: const Cell.text('merged and very long'),
        },
      },
      merges: [CellRange.parse('D1:E1')],
    );
    expect(estimateColumnWidths(sheet), {0: 12.0, 1: 12.0, 2: 8.0});
  });
}
