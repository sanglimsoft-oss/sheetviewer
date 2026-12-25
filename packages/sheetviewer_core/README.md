# sheetviewer_core

Pure Dart logic for viewing spreadsheets: reads XLSX, XLSM, CSV and TSV from
bytes, formats numbers and dates, searches, and exports sheets to CSV.

```dart
final book = openWorkbook(bytes, fileName: 'report.xlsx');
final sheet = book.sheet(0); // parsed on first use
print(sheet.cell(0, 0)?.displayText(book.dateSystem));
final hits = searchWorkbook(book, 'total').take(20).toList();
final csv = exportCsv(sheet, dateSystem: book.dateSystem);
```

Failures are reported as `SheetException` with a `SheetError` kind: encrypted,
legacy `.xls`, corrupt, unsupported, too large, or unsupported encoding.
Size limits against zip bombs are set with `OpenLimits`.

## Limits

- Read only. Formulas are not calculated; the saved result is shown. Cells that
  follow a shared formula have no formula text.
- No charts, images, comments, conditional formatting, data validation,
  borders or font sizes. Rich text is flattened.
- Number formats: fractions fall back to `General`, conditions such as
  `[>100]` and format colors are ignored, month and day names are English.
  Locale-dependent built-in dates are shown as `yyyy-mm-dd`.
- Zip64 and `.xlsb` are not supported.
- Text files must be UTF-8 or UTF-16. CP949 and other legacy encodings are
  rejected.

## License

Apache-2.0. See `LICENSE` and `NOTICE`.
