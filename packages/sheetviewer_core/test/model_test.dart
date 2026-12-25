import 'dart:convert';

import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

void main() {
  test('cell references', () {
    expect(columnName(0), 'A');
    expect(columnName(26), 'AA');
    expect(columnName(16383), 'XFD');
    expect(CellRef.parse(r'$AB$12'), const CellRef(11, 27));
    for (final bad in ['', 'A0', '1A', 'XFE1', 'A1048577']) {
      expect(() => CellRef.parse(bad), throwsFormatException, reason: bad);
    }
    expect(() => CellRange.parse('B2:A1'), throwsFormatException);
  });

  test('sheet JSON round trip ignores unknown fields', () {
    final sheet = Sheet(
      name: 's',
      rows: {
        1: {
          2: const Cell.number(
            5,
            style: CellStyle(bold: true, fillColor: 0xff000000),
            formula: 'A1',
          ),
        },
      },
      merges: [CellRange.parse('A1:B2')],
      columnWidths: {0: 9.5},
      frozenRows: 1,
    );
    final json = jsonDecode(jsonEncode(sheet.toJson())) as Map<String, Object?>;
    final copy = Sheet.fromJson({...json, 'extra': 1});
    expect(copy.toJson(), sheet.toJson());
    expect(copy.cell(1, 2), sheet.cell(1, 2));
    expect(copy.copyWith(name: 't').name, 't');
    expect(() => copy.rows[0] = {}, throwsUnsupportedError);
  });

  test('broken JSON is a FormatException', () {
    for (final json in <Map<String, Object?>>[
      {},
      {'version': 2, 'name': 's'},
      {'version': 1},
      {'version': 1, 'name': 's', 'cells': 'no'},
      {
        'version': 1,
        'name': 's',
        'cells': [
          {'ref': 'A1', 'type': 'number', 'value': 'x'},
        ],
      },
    ]) {
      expect(() => Sheet.fromJson(json), throwsFormatException);
    }
    const info = SheetInfo('a', visibility: SheetVisibility.hidden);
    expect(SheetInfo.fromJson(info.toJson()).visibility, info.visibility);
  });
}
