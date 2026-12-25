import 'dart:typed_data';

import 'date_system.dart';
import 'errors.dart';
import 'limits.dart';
import 'sheet.dart';
import 'style.dart';
import 'workbook.dart';
import 'xlsx_sheet.dart';
import 'xlsx_strings.dart';
import 'xlsx_styles.dart';
import 'xlsx_xml.dart';
import 'zip.dart';

/// An XLSX or XLSM workbook. Macros are never read or run.
final class XlsxWorkbook extends Workbook {
  XlsxWorkbook._(
    this._zip,
    this._limits,
    this.sheets,
    this._paths,
    this.dateSystem,
    this._stringsPath,
    this._styles,
  );

  /// Reads the workbook structure and styles; cells are read per sheet.
  factory XlsxWorkbook.open(
    Uint8List bytes, {
    OpenLimits limits = const OpenLimits(),
  }) {
    if (bytes.length > limits.maxFileBytes) {
      throw const SheetException(SheetError.tooLarge, 'File too large');
    }
    final zip = ZipReader(bytes, limits);
    const unsupported = SheetException(
      SheetError.unsupported,
      'Not an XLSX workbook',
    );
    var workbookPath = 'xl/workbook.xml';
    for (final r in elements(
      partDocument(zip, '_rels/.rels'),
      'Relationship',
    )) {
      if (r.getAttribute('Type')?.endsWith('/officeDocument') ?? false) {
        workbookPath = _resolve('', r.getAttribute('Target') ?? '');
      }
    }
    if (workbookPath.endsWith('.bin')) throw unsupported;
    final workbook = partDocument(zip, workbookPath);
    if (workbook == null || workbook.name.local != 'workbook') {
      throw unsupported;
    }

    final slash = workbookPath.lastIndexOf('/') + 1;
    final folder = workbookPath.substring(0, slash);
    final targets = <String, String>{};
    String? stringsPath, stylesPath, themePath;
    for (final r in elements(
      partDocument(
        zip,
        '${folder}_rels/${workbookPath.substring(slash)}.rels',
      ),
      'Relationship',
    )) {
      final target = _resolve(folder, r.getAttribute('Target') ?? '');
      final type = r.getAttribute('Type') ?? '';
      targets[r.getAttribute('Id') ?? ''] = target;
      if (type.endsWith('/sharedStrings')) stringsPath = target;
      if (type.endsWith('/styles')) stylesPath = target;
      if (type.endsWith('/theme')) themePath = target;
    }

    final sheets = <SheetInfo>[];
    final paths = <String>[];
    for (final s in elements(workbook, 'sheet')) {
      final id = s.attributes
          .where((a) => a.name.local == 'id' && a.name.prefix != null)
          .firstOrNull
          ?.value;
      final path = targets[id];
      if (path == null || !zip.contains(path)) {
        throw const SheetException(SheetError.corrupt, 'Missing worksheet');
      }
      paths.add(path);
      sheets.add(
        SheetInfo(
          s.getAttribute('name') ?? 'Sheet${sheets.length + 1}',
          visibility: switch (s.getAttribute('state')) {
            'hidden' => SheetVisibility.hidden,
            'veryHidden' => SheetVisibility.veryHidden,
            _ => SheetVisibility.visible,
          },
        ),
      );
    }
    final date1904 = firstElement(
      workbook,
      'workbookPr',
    )?.getAttribute('date1904');
    final theme =
        readThemeColors(zip, themePath ?? '${folder}theme/theme1.xml');
    return XlsxWorkbook._(
      zip,
      limits,
      List.unmodifiable(sheets),
      paths,
      date1904 == '1' || date1904 == 'true'
          ? DateSystem.excel1904
          : DateSystem.excel1900,
      stringsPath ?? '${folder}sharedStrings.xml',
      readStyles(zip, stylesPath ?? '${folder}styles.xml', theme),
    );
  }

  final ZipReader _zip;
  final OpenLimits _limits;
  final List<String> _paths;
  final String _stringsPath;
  final List<CellStyle> _styles;

  @override
  final List<SheetInfo> sheets;

  @override
  final DateSystem dateSystem;

  late final List<String> _strings = readSharedStrings(
    partEvents(_zip, _stringsPath),
  );

  @override
  Sheet readSheet(int index) => readWorksheet(
        sheets[index].name,
        partEvents(_zip, _paths[index]),
        strings: _strings,
        styles: _styles,
        dateSystem: dateSystem,
        limits: _limits,
      );

  static String _resolve(String folder, String target) {
    final parts = <String>[];
    final path =
        target.startsWith('/') ? target.substring(1) : '$folder$target';
    for (final part in path.split('/')) {
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (part.isNotEmpty && part != '.') {
        parts.add(part);
      }
    }
    return parts.join('/');
  }
}
