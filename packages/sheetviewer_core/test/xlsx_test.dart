import 'dart:typed_data';

import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('reads cell types, shared strings and formulas', () {
    final book = XlsxWorkbook.open(
      xlsxOf(
        {
          'Data': '<sheetData><row r="1">'
              '<c r="A1" t="s"><v>0</v></c>'
              '<c r="B1"><v>42.5</v></c>'
              '<c r="C1" t="b"><v>1</v></c>'
              '<c r="D1" t="e"><v>#DIV/0!</v></c>'
              '<c r="E1" t="inlineStr"><is><t>in</t><r><t>line</t></r></is></c>'
              '<c r="F1"><f>B1*2</f><v>85</v></c>'
              '<c r="G1" t="str"><f>"a"&amp;"b"</f><v>ab</v></c>'
              '</row><row r="100000"><c r="XFD100000"><v>1</v></c></row>'
              '</sheetData>',
        },
        sharedStrings:
            '<si><r><t>Hel</t></r><r><t xml:space="preserve">lo </t></r>'
            '<rPh sb="0" eb="1"><t>x</t></rPh></si>',
      ),
    );
    final sheet = book.sheet(0);
    expect(sheet.cell(0, 0)!.value, 'Hello ');
    expect(sheet.cell(0, 1)!.value, 42.5);
    expect(sheet.cell(0, 2)!.value, true);
    expect(sheet.cell(0, 3)!.type, CellType.error);
    expect(sheet.cell(0, 4)!.value, 'inline');
    expect(sheet.cell(0, 5)!.formula, 'B1*2');
    expect(sheet.cell(0, 5)!.value, 85);
    expect(sheet.cell(0, 6)!.value, 'ab');
    expect(sheet.cell(0, 6)!.formula, '"a"&"b"');
    expect(sheet.rows.keys, [0, 99999]);
    expect(sheet.columnCount, 16384);
    expect(identical(book.sheet(0), sheet), isTrue);
  });

  test('reads layout: merges, sizes and frozen panes', () {
    final sheet = XlsxWorkbook.open(
      xlsxOf({
        'L': '<sheetViews><sheetView><pane xSplit="1" ySplit="2" '
            'state="frozen"/></sheetView></sheetViews>'
            '<cols><col min="2" max="3" width="20"/>'
            '<col min="4" max="4" width="9" hidden="1"/></cols>'
            '<sheetData><row r="2" ht="30"/><row hidden="1"/></sheetData>'
            '<mergeCells><mergeCell ref="A1:C2"/></mergeCells>',
      }),
    ).sheet(0);
    expect(sheet.frozenColumns, 1);
    expect(sheet.frozenRows, 2);
    expect(sheet.columnWidths, {1: 20.0, 2: 20.0, 3: 0.0});
    expect(sheet.rowHeights, {1: 30.0, 2: 0.0});
    expect(sheet.merges.single, CellRange.parse('A1:C2'));
  });

  test('lists hidden sheets and parses them only on demand', () {
    final book = XlsxWorkbook.open(
      xlsxOf({'One': '<sheetData/>', 'Two': '<broken>'}, hidden: {'Two'}),
    );
    expect(book.sheets.map((s) => s.name), ['One', 'Two']);
    expect(book.sheets[1].visibility, SheetVisibility.hidden);
    expect(book.sheet(0).rowCount, 0);
    expect(() => book.sheet(1), throwsSheet(SheetError.corrupt));
  });

  test('applies the 1904 date system', () {
    final book = XlsxWorkbook.open(
      xlsxOf(
        {'D': '<sheetData><row><c s="1"><v>1</v></c></row></sheetData>'},
        styles: '<cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs>',
        date1904: true,
      ),
    );
    expect(book.dateSystem, DateSystem.excel1904);
    expect(
        book.sheet(0).cell(0, 0)!.displayText(book.dateSystem), '1904-01-02');
  });

  test('rejects bad shared string indexes and values', () {
    for (final body in ['<c t="s"><v>3</v></c>', '<c><v>abc</v></c>']) {
      final book = XlsxWorkbook.open(
        xlsxOf({'S': '<sheetData><row>$body</row></sheetData>'}),
      );
      expect(() => book.sheet(0), throwsSheet(SheetError.corrupt));
    }
  });

  test('enforces size limits', () {
    final bytes = xlsxOf({
      'S': '<sheetData><row><c><v>1</v></c><c><v>2</v></c></row></sheetData>',
    });
    expect(
      () => XlsxWorkbook.open(
        bytes,
        limits: const OpenLimits(maxCells: 1),
      ).sheet(0),
      throwsSheet(SheetError.tooLarge),
    );
    expect(
      () =>
          XlsxWorkbook.open(bytes, limits: const OpenLimits(maxPartBytes: 16)),
      throwsSheet(SheetError.tooLarge),
    );
    expect(
      () =>
          XlsxWorkbook.open(bytes, limits: const OpenLimits(maxFileBytes: 16)),
      throwsSheet(SheetError.tooLarge),
    );
  });

  test('stops an entry that inflates past its declared size', () {
    final bytes = zipOf({'xl/workbook.xml': '<workbook>${' ' * 5000}'});
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i + 28 < bytes.length; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint32(i + 24, 10, Endian.little);
      }
    }
    expect(() => XlsxWorkbook.open(bytes), throwsSheet(SheetError.corrupt));
  });
}
