import 'package:xml/xml.dart';

import 'number_format.dart';
import 'style.dart';
import 'theme_color.dart';
import 'xlsx_xml.dart';
import 'zip.dart';

// The legacy 56 color palette; indexes 0-7 repeat 8-15.
const _palette = [
  0x000000, 0xffffff, 0xff0000, 0x00ff00, 0x0000ff, 0xffff00, 0xff00ff, //
  0x00ffff, 0x000000, 0xffffff, 0xff0000, 0x00ff00, 0x0000ff, 0xffff00,
  0xff00ff, 0x00ffff, 0x800000, 0x008000, 0x000080, 0x808000, 0x800080,
  0x008080, 0xc0c0c0, 0x808080, 0x9999ff, 0x993366, 0xffffcc, 0xccffff,
  0x660066, 0xff8080, 0x0066cc, 0xccccff, 0x000080, 0xff00ff, 0xffff00,
  0x00ffff, 0x800080, 0x800000, 0x008080, 0x0000ff, 0x00ccff, 0xccffff,
  0xccffcc, 0xffff99, 0x99ccff, 0xff99cc, 0xcc99ff, 0xffcc99, 0x3366ff,
  0x33cccc, 0x99cc00, 0xffcc00, 0xff9900, 0xff6600, 0x666699, 0x969696,
  0x003366, 0x339966, 0x003300, 0x333300, 0x993300, 0x993366, 0x333399,
  0x333333,
];

/// Reads the theme colors in style index order.
List<int> readThemeColors(ZipReader zip, String path) {
  final scheme = firstElement(partDocument(zip, path), 'clrScheme');
  final colors = [...defaultThemeColors];
  const names = [
    'lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', //
    'accent4', 'accent5', 'accent6', 'hlink', 'folHlink',
  ];
  for (var i = 0; i < names.length; i++) {
    final color = firstElement(scheme, names[i])?.childElements.firstOrNull;
    final value = color?.getAttribute(
      color.name.local == 'sysClr' ? 'lastClr' : 'val',
    );
    final rgb = int.tryParse(value ?? '', radix: 16);
    if (rgb != null) colors[i] = 0xff000000 | rgb;
  }
  return colors;
}

/// Reads the cell formats; a cell's `s` attribute indexes the result.
List<CellStyle> readStyles(ZipReader zip, String path, List<int> theme) {
  final root = partDocument(zip, path);
  if (root == null) return const [];
  List<XmlElement> section(String list, String item) => [
        ...?root.childElements
            .where((e) => e.name.local == list)
            .firstOrNull
            ?.childElements
            .where((e) => e.name.local == item),
      ];
  final custom = [
    for (final c in elements(firstElement(root, 'indexedColors'), 'rgbColor'))
      (int.tryParse(c.getAttribute('rgb') ?? '', radix: 16) ?? 0) & 0xffffff,
  ];
  final palette = custom.isEmpty ? _palette : custom;

  int? color(XmlElement? e) {
    if (e == null) return null;
    int? argb;
    final rgb = int.tryParse(e.getAttribute('rgb') ?? '', radix: 16);
    final themeIndex = int.tryParse(e.getAttribute('theme') ?? '');
    final indexed = int.tryParse(e.getAttribute('indexed') ?? '');
    if (rgb != null) {
      // Some writers leave alpha as 00 while meaning opaque.
      argb = 0xff000000 | rgb & 0xffffff;
    } else if (themeIndex != null &&
        themeIndex >= 0 &&
        themeIndex < theme.length) {
      argb = theme[themeIndex];
    } else if (indexed != null && indexed >= 0 && indexed < palette.length) {
      argb = 0xff000000 | palette[indexed];
    }
    final tint = double.tryParse(e.getAttribute('tint') ?? '') ?? 0;
    return argb == null ? null : applyTint(argb, tint);
  }

  XmlElement? child(XmlElement? e, String name) =>
      e?.childElements.where((c) => c.name.local == name).firstOrNull;
  bool flag(XmlElement? e) =>
      e != null && !const ['0', 'false'].contains(e.getAttribute('val'));

  final formats = <int, String>{
    for (final f in section('numFmts', 'numFmt'))
      int.tryParse(f.getAttribute('numFmtId') ?? '') ?? -1:
          f.getAttribute('formatCode') ?? 'General',
  };
  final fonts = section('fonts', 'font');
  final fills = section('fills', 'fill');
  T? at<T>(List<T> list, XmlElement xf, String name) {
    final i = int.tryParse(xf.getAttribute(name) ?? '');
    return i != null && i >= 0 && i < list.length ? list[i] : null;
  }

  return [
    for (final xf in section('cellXfs', 'xf'))
      () {
        final font = at(fonts, xf, 'fontId');
        final pattern = child(at(fills, xf, 'fillId'), 'patternFill');
        final filled =
            (pattern?.getAttribute('patternType') ?? 'none') != 'none';
        final alignment = child(xf, 'alignment');
        final id = int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0;
        return CellStyle(
          bold: flag(child(font, 'b')),
          italic: flag(child(font, 'i')),
          // Theme color 1 is the ordinary text color.
          textColor: child(font, 'color')?.getAttribute('theme') == '1' &&
                  child(font, 'color')?.getAttribute('tint') == null
              ? null
              : color(child(font, 'color')),
          fillColor: filled ? color(child(pattern, 'fgColor')) : null,
          wrap:
              const ['1', 'true'].contains(alignment?.getAttribute('wrapText')),
          horizontal: switch (alignment?.getAttribute('horizontal')) {
            'left' => HorizontalAlignment.left,
            'center' || 'centerContinuous' => HorizontalAlignment.center,
            'right' => HorizontalAlignment.right,
            'justify' || 'distributed' => HorizontalAlignment.justify,
            'fill' => HorizontalAlignment.fill,
            _ => HorizontalAlignment.general,
          },
          vertical: switch (alignment?.getAttribute('vertical')) {
            'top' => VerticalAlignment.top,
            'center' => VerticalAlignment.center,
            _ => VerticalAlignment.bottom,
          },
          numberFormat: formats[id] ?? builtInNumberFormat(id),
        );
      }(),
  ];
}
