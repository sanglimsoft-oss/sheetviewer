import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

/// Matches a [SheetException] of the given kind.
Matcher throwsSheet(SheetError kind) =>
    throwsA(isA<SheetException>().having((e) => e.kind, 'kind', kind));

/// Zips text entries.
Uint8List zipOf(Map<String, String> files) {
  final archive = Archive();
  for (final e in files.entries) {
    final data = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Builds a minimal workbook. [sheets] maps names to worksheet bodies.
Uint8List xlsxOf(
  Map<String, String> sheets, {
  String? sharedStrings,
  String? styles,
  String? theme,
  bool date1904 = false,
  Set<String> hidden = const {},
}) {
  final entries = StringBuffer();
  final relations = StringBuffer();
  final parts = <String, String>{};
  var n = 0;
  for (final sheet in sheets.entries) {
    n++;
    final state = hidden.contains(sheet.key) ? ' state="hidden"' : '';
    entries.write(
      '<sheet name="${sheet.key}" sheetId="$n" r:id="rId$n"$state/>',
    );
    relations.write(
      '<Relationship Id="rId$n" Type="$_rel/worksheet" '
      'Target="worksheets/sheet$n.xml"/>',
    );
    parts['xl/worksheets/sheet$n.xml'] =
        '<worksheet>${sheet.value}</worksheet>';
  }
  return zipOf({
    '_rels/.rels': '<Relationships><Relationship Id="rId1" '
        'Type="$_rel/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml': '<workbook xmlns:r="$_rel">'
        '<workbookPr date1904="${date1904 ? 1 : 0}"/>'
        '<sheets>$entries</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships>$relations</Relationships>',
    ...parts,
    if (sharedStrings != null)
      'xl/sharedStrings.xml': '<sst>$sharedStrings</sst>',
    if (styles != null) 'xl/styles.xml': '<styleSheet>$styles</styleSheet>',
    if (theme != null) 'xl/theme/theme1.xml': theme,
  });
}
