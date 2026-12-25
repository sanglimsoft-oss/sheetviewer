import 'dart:convert';
import 'dart:typed_data';

import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  Uint8List text(String s) => Uint8List.fromList(utf8.encode(s));
  const ole = [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1];

  test('opens CSV and TSV as one text sheet', () {
    final book = openWorkbook(text('id\tn\n007\t1'), fileName: 'a/list.tsv');
    expect(book, isA<CsvWorkbook>());
    expect(book.sheets.single.name, 'list');
    expect(book.sheet(0).cell(1, 0)!.value, '007');
  });

  test('opens XLSX by content', () {
    final book = openWorkbook(xlsxOf({'S': '<sheetData/>'}), fileName: 'x.csv');
    expect(book, isA<XlsxWorkbook>());
  });

  test('tells failure causes apart', () {
    final encrypted = Uint8List.fromList([
      ...ole,
      for (final u in 'EncryptedPackage'.codeUnits) ...[u, 0],
    ]);
    expect(() => openWorkbook(encrypted), throwsSheet(SheetError.encrypted));
    expect(
      () => openWorkbook(Uint8List.fromList(ole)),
      throwsSheet(SheetError.legacyXls),
    );
    expect(
      () => openWorkbook(text('PK nonsense')),
      throwsSheet(SheetError.corrupt),
    );
    expect(
      () => openWorkbook(text('hello'), fileName: 'a.xlsx'),
      throwsSheet(SheetError.corrupt),
    );
    expect(
      () => openWorkbook(zipOf({'a.txt': 'x'})),
      throwsSheet(SheetError.unsupported),
    );
    expect(
      () => openWorkbook(text('%PDF-1.7')),
      throwsSheet(SheetError.unsupported),
    );
    final xlsx = xlsxOf({'S': '<sheetData/>'});
    expect(
      () => openWorkbook(Uint8List.sublistView(xlsx, 0, xlsx.length - 30)),
      throwsSheet(SheetError.corrupt),
    );
  });
}
