import 'dart:convert';
import 'dart:typed_data';

import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('parses quotes, newlines and empty fields', () {
    expect(parseCsv('a,"b,1","x""y"\r\n"line\nbreak",,\n'), [
      ['a', 'b,1', 'x"y'],
      ['line\nbreak', '', ''],
    ]);
    expect(parseCsv(''), isEmpty);
  });

  test('detects delimiters', () {
    expect(detectDelimiter('a;b;c\n1,5;2;3'), ';');
    expect(detectDelimiter('a\tb\n1\t2'), '\t');
    expect(detectDelimiter('a|b|c\n1|2|3'), '|');
    expect(detectDelimiter('single'), ',');
    expect(parseCsv('sep=;\na;b'), [
      ['a', 'b'],
    ]);
  });

  test('rejects broken input', () {
    expect(() => parseCsv('"open'), throwsSheet(SheetError.corrupt));
    expect(
      () => parseCsv('a,b,c', maxFields: 2),
      throwsSheet(SheetError.tooLarge),
    );
    expect(() => parseCsv('a', delimiter: '"'), throwsArgumentError);
  });

  test('decodes UTF-8 and UTF-16', () {
    Uint8List bytes(List<int> b) => Uint8List.fromList(b);
    expect(decodeText(bytes([0xef, 0xbb, 0xbf, 0x61])), 'a');
    expect(decodeText(bytes(utf8.encode('한'))), '한');
    expect(decodeText(bytes([0xff, 0xfe, 0x5c, 0xd5])), '한');
    expect(decodeText(bytes([0xfe, 0xff, 0xd5, 0x5c])), '한');
    expect(decodeText(bytes([0x61, 0, 0x2c, 0, 0x62, 0])), 'a,b');
    // "한글" in CP949.
    expect(
      () => decodeText(bytes([0xc7, 0xd1, 0xb1, 0xdb])),
      throwsSheet(SheetError.unsupportedEncoding),
    );
  });
}
