import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../platform/files.dart';
import 'grid_layout.dart';
import 'pdf_layout.dart';

/// Runs heavy work away from the UI. Tests replace it with a direct call.
typedef Compute = Future<T> Function<T>(FutureOr<T> Function() work);

final computeProvider = Provider<Compute>((ref) => Isolate.run);

const maxSearchHits = 500;

/// A parsed sheet with the column widths estimated from its text.
typedef LoadedSheet = ({Sheet sheet, Map<int, double> fitted});

// Top level so that the isolate closures capture only their arguments.

Future<Workbook> openDocument(
  Compute compute,
  FileBridge bridge,
  Uint8List bytes,
  String name,
) async {
  try {
    return await compute(_opener(bytes, name));
  } on SheetException catch (error) {
    if (error.kind != SheetError.unsupportedEncoding) rethrow;
    // Zero bytes mean a binary file, which CP949 would turn into noise.
    if (bytes.contains(0)) {
      throw const SheetException(SheetError.unsupported, 'Binary file');
    }
    final text = await bridge.decodeCp949(bytes);
    if (text == null) rethrow;
    return compute(_csvParser(text, name));
  }
}

Workbook Function() _opener(Uint8List bytes, String name) =>
    () => openWorkbook(bytes, fileName: name);

Workbook Function() _csvParser(String text, String name) =>
    () => CsvWorkbook.parse(
      text,
      name: baseName(name),
      delimiter: name.toLowerCase().endsWith('.tsv') ? '\t' : null,
    );

/// [fileName] without its extension.
String baseName(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

/// [name] as a file name: no reserved characters, and short enough for the
/// 255 byte limit even in Korean.
String exportName(String name) => String.fromCharCodes(
  name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_').runes.take(60),
);

Future<LoadedSheet> loadSheet(Compute compute, Workbook book, int index) =>
    compute(_sheetLoader(book, index));

LoadedSheet Function() _sheetLoader(Workbook book, int index) => () {
  final sheet = book.readSheet(index);
  return (
    sheet: sheet,
    fitted: estimateColumnWidths(sheet, dateSystem: book.dateSystem),
  );
};

Future<List<SearchHit>> search(
  Compute compute,
  Workbook book,
  String query, {
  required bool includeHidden,
}) => compute(_searcher(book, query, includeHidden));

List<SearchHit> Function() _searcher(Workbook book, String query, bool all) =>
    () => searchWorkbook(
      book,
      query,
      includeHidden: all,
    ).take(maxSearchHits).toList();

/// The sheet as CSV bytes, with a byte order mark so that other spreadsheet
/// apps read Korean text correctly.
Future<Uint8List> csvBytes(Compute compute, Sheet sheet, DateSystem dates) =>
    compute(_csvWriter(sheet, dates));

Uint8List Function() _csvWriter(Sheet sheet, DateSystem dates) =>
    () => utf8.encode(
      '\uFEFF${exportCsv(sheet, dateSystem: dates, escapeFormulas: true)}',
    );

/// The PDF pages of a sheet. A large one takes long enough to drop frames.
Future<Map<String, Object?>> pdfDocument(
  Compute compute,
  GridLayout layout,
  DateSystem dates,
) => compute(_pdfWriter(layout, dates));

Map<String, Object?> Function() _pdfWriter(
  GridLayout layout,
  DateSystem dates,
) =>
    () => layoutPdf(layout, dates);
