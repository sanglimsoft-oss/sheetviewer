import 'dart:convert';
import 'dart:typed_data';

import 'cell.dart';
import 'csv.dart';
import 'date_system.dart';
import 'errors.dart';
import 'limits.dart';
import 'sheet.dart';
import 'text_decoding.dart';
import 'workbook.dart';
import 'xlsx_reader.dart';

/// A CSV or TSV file as a single sheet. Every field stays text, so leading
/// zeros and long identifiers are preserved.
final class CsvWorkbook extends Workbook {
  CsvWorkbook._(this._sheet);

  /// Parses delimited [text].
  factory CsvWorkbook.parse(
    String text, {
    String name = 'Sheet1',
    String? delimiter,
    OpenLimits limits = const OpenLimits(),
  }) {
    final records = parseCsv(
      text,
      delimiter: delimiter,
      maxFields: limits.maxCells,
    );
    return CsvWorkbook._(
      Sheet(
        name: name,
        rows: {
          for (var r = 0; r < records.length; r++)
            r: {
              for (var c = 0; c < records[r].length; c++)
                if (records[r][c].isNotEmpty) c: Cell.text(records[r][c]),
            },
        },
      ),
    );
  }

  final Sheet _sheet;

  @override
  late final List<SheetInfo> sheets = List.unmodifiable([
    SheetInfo(_sheet.name),
  ]);

  @override
  DateSystem get dateSystem => DateSystem.excel1900;

  @override
  Sheet readSheet(int index) {
    RangeError.checkValidIndex(index, sheets);
    return _sheet;
  }
}

/// Opens spreadsheet [bytes], detecting the format from content first.
///
/// [fileName] only helps to name a CSV sheet and to pick the tab delimiter for
/// `.tsv`. Failures are reported as a [SheetException].
Workbook openWorkbook(
  Uint8List bytes, {
  String? fileName,
  OpenLimits limits = const OpenLimits(),
}) {
  if (bytes.length > limits.maxFileBytes) {
    throw const SheetException(SheetError.tooLarge, 'File too large');
  }
  if (_startsWith(bytes, const [0xd0, 0xcf, 0x11, 0xe0])) {
    // Encrypted OOXML is an OLE container with these stream names.
    if (_containsUtf16(bytes, 'EncryptedPackage')) {
      throw const SheetException(SheetError.encrypted, 'Password protected');
    }
    throw const SheetException(SheetError.legacyXls, 'Legacy .xls file');
  }
  if (_startsWith(bytes, const [0x50, 0x4b])) {
    return XlsxWorkbook.open(bytes, limits: limits);
  }
  // Pre-OLE BIFF streams start with a BOF record.
  if (bytes.length > 3 &&
      bytes[0] == 0x09 &&
      bytes[1] <= 0x08 &&
      bytes[1].isEven &&
      bytes[3] == 0) {
    throw const SheetException(SheetError.legacyXls, 'Legacy .xls file');
  }
  final lower = fileName?.toLowerCase() ?? '';
  if (lower.endsWith('.xlsx') || lower.endsWith('.xlsm')) {
    throw const SheetException(SheetError.corrupt, 'Not a zip archive');
  }
  if (_startsWith(bytes, ascii.encode('%PDF'))) {
    throw const SheetException(SheetError.unsupported, 'PDF file');
  }
  final base = fileName?.split(RegExp(r'[/\\]')).last ?? '';
  final dot = base.lastIndexOf('.');
  final name = dot > 0 ? base.substring(0, dot) : base;
  return CsvWorkbook.parse(
    decodeText(bytes),
    name: name.isEmpty ? 'Sheet1' : name,
    delimiter: lower.endsWith('.tsv') ? '\t' : null,
    limits: limits,
  );
}

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

bool _containsUtf16(Uint8List bytes, String text) {
  final needle = [
    for (final unit in text.codeUnits) ...[unit, 0],
  ];
  for (var i = 0; i + needle.length <= bytes.length; i++) {
    var j = 0;
    while (j < needle.length && bytes[i + j] == needle[j]) {
      j++;
    }
    if (j == needle.length) return true;
  }
  return false;
}
