// Walks through the main screens with made-up data. To save them for the README:
// SHOTS=1 flutter test test/readme
import 'dart:convert';

// The core package reads workbooks with it; here it writes the sample one.
// ignore: depend_on_referenced_packages
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheetviewer/features/viewer/sheet_grid.dart';

import '../app_test.dart' show FakeBridge, MemoryStore, app;
import 'shot.dart';

const _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Style numbers in [_styles].
const _title = 1, _head = 2, _money = 3, _total = 4, _band = 5;

const _styles =
    '<styleSheet>'
    '<fonts><font><sz val="11"/></font>'
    '<font><b/><sz val="14"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/></font>'
    '<font><b/><sz val="11"/></font></fonts>'
    '<fills><fill/><fill/>'
    '<fill><patternFill patternType="solid">'
    '<fgColor rgb="FF2F6B57"/></patternFill></fill>'
    '<fill><patternFill patternType="solid">'
    '<fgColor rgb="FFE3EFE9"/></patternFill></fill></fills>'
    '<borders><border/></borders>'
    '<cellXfs><xf/>'
    '<xf fontId="1"/>'
    '<xf fontId="2" fillId="2"/>'
    '<xf numFmtId="3"/>'
    '<xf fontId="3" fillId="3" numFmtId="3"/>'
    '<xf fillId="3"/>'
    '</cellXfs></styleSheet>';

String _cell(int column, int row, Object value, int style) {
  final ref = '${String.fromCharCode(65 + column)}$row';
  return value is num
      ? '<c r="$ref" s="$style"><v>$value</v></c>'
      : '<c r="$ref" s="$style" t="inlineStr"><is><t>$value</t></is></c>';
}

String _sheet(String title, List<String> months) {
  const items = [
    ('Rent', 1200),
    ('Groceries', 420),
    ('Electricity', 86),
    ('Water', 34),
    ('Internet', 45),
    ('Phone', 38),
    ('Transport', 112),
    ('Dining out', 160),
    ('Books', 42),
    ('Gym', 55),
    ('Gifts', 70),
    ('Pet food', 64),
    ('Insurance', 130),
    ('Household', 90),
    ('Clothes', 120),
    ('Savings', 500),
  ];
  String row(int n, List<Object> values, int style, [int? numbers]) =>
      '<row r="$n">${[for (final (i, v) in values.indexed) _cell(i, n, v, v is num ? numbers ?? style : style)].join()}</row>';
  final rows = StringBuffer()
    ..write(row(1, [title], _title))
    ..write(row(3, ['Item', ...months], _head));
  final sums = List.filled(months.length, 0);
  for (final (i, (name, base)) in items.indexed) {
    final values = [
      for (var m = 0; m < months.length; m++)
        base + (base > 100 && i > 0 ? (i * 7 + m * 13) % 40 : 0),
    ];
    for (var m = 0; m < months.length; m++) {
      sums[m] += values[m];
    }
    rows.write(
      row(
        i + 4,
        [name, ...values],
        i.isOdd ? _band : 0,
        i.isOdd ? _total : _money,
      ),
    );
  }
  rows.write(row(items.length + 4, ['Total', ...sums], _total));
  return '<worksheet><sheetViews><sheetView>'
      '<pane xSplit="1" ySplit="3" state="frozen"/>'
      '</sheetView></sheetViews>'
      '<cols><col min="1" max="1" width="16" customWidth="1"/>'
      '<col min="2" max="4" width="10" customWidth="1"/></cols>'
      '<sheetData>$rows</sheetData>'
      '<mergeCells><mergeCell ref="A1:D1"/></mergeCells></worksheet>';
}

Uint8List _workbook() {
  final names = ['Q1', 'Q2', 'Q3'];
  final parts = {
    '_rels/.rels':
        '<Relationships><Relationship Id="rId1" '
        'Type="$_rel/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml':
        '<workbook xmlns:r="$_rel"><sheets>'
        '${[for (final (i, n) in names.indexed) '<sheet name="$n" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships>'
        '${[for (var i = 1; i <= 3; i++) '<Relationship Id="rId$i" Type="$_rel/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '</Relationships>',
    'xl/styles.xml': _styles,
    'xl/worksheets/sheet1.xml': _sheet('Household budget · Q1', [
      'Jan',
      'Feb',
      'Mar',
    ]),
    'xl/worksheets/sheet2.xml': _sheet('Household budget · Q2', [
      'Apr',
      'May',
      'Jun',
    ]),
    'xl/worksheets/sheet3.xml': _sheet('Household budget · Q3', [
      'Jul',
      'Aug',
      'Sep',
    ]),
  };
  final archive = Archive();
  for (final MapEntry(:key, :value) in parts.entries) {
    final data = utf8.encode(value);
    archive.addFile(ArchiveFile(key, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _Bridge extends FakeBridge {
  _Bridge() : super('', name: 'budget.xlsx');

  @override
  Future<Uint8List> read(String token) async => _workbook();
}

void main() {
  setUpAll(loadShotFonts);

  testWidgets('screenshots', (tester) async {
    usePhone(tester);
    final store = MemoryStore()
      ..json = jsonEncode([
        for (final (name, day) in [
          ('budget.xlsx', 19),
          ('book-club.csv', 17),
          ('garden-plan.xlsx', 12),
          ('workout-log.csv', 8),
          ('recipe-costs.xlsx', 3),
        ])
          {
            'token': name,
            'name': name,
            'openedAt': DateTime(2026, 12, day, 18).millisecondsSinceEpoch,
          },
      ]);
    await tester.pumpWidget(app(_Bridge(), store));
    await tester.pumpAndSettle();
    await saveShot(tester, 'home');

    await tester.tap(find.text('budget.xlsx'));
    await tester.pumpAndSettle();
    await saveShot(tester, 'sheet');

    await tester.tapAt(
      tester.getTopLeft(find.byType(SheetGrid)) + const Offset(200, 90),
    );
    await tester.pumpAndSettle();
    await saveShot(tester, 'cell');
  });
}
