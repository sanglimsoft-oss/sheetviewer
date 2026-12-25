import 'date_format.dart';
import 'date_system.dart';
import 'format_tokens.dart';
import 'numeric_format.dart';

const _builtIn = <int, String>{
  0: 'General',
  1: '0',
  2: '0.00',
  3: '#,##0',
  4: '#,##0.00',
  5: r'$#,##0_);($#,##0)',
  6: r'$#,##0_);[Red]($#,##0)',
  7: r'$#,##0.00_);($#,##0.00)',
  8: r'$#,##0.00_);[Red]($#,##0.00)',
  9: '0%',
  10: '0.00%',
  11: '0.00E+00',
  12: '# ?/?',
  13: '# ??/??',
  // Ids 14 and 22 follow the system locale in Excel; ISO order is unambiguous.
  14: 'yyyy-mm-dd',
  15: 'd-mmm-yy',
  16: 'd-mmm',
  17: 'mmm-yy',
  18: 'h:mm AM/PM',
  19: 'h:mm:ss AM/PM',
  20: 'h:mm',
  21: 'h:mm:ss',
  22: 'yyyy-mm-dd h:mm',
  37: '#,##0_);(#,##0)',
  38: '#,##0_);[Red](#,##0)',
  39: '#,##0.00_);(#,##0.00)',
  40: '#,##0.00_);[Red](#,##0.00)',
  41: '_(* #,##0_);_(* (#,##0);_(* "-"_);_(@_)',
  42: r'_($* #,##0_);_($* (#,##0);_($* "-"_);_(@_)',
  43: '_(* #,##0.00_);_(* (#,##0.00);_(* "-"??_);_(@_)',
  44: r'_($* #,##0.00_);_($* (#,##0.00);_($* "-"??_);_(@_)',
  45: 'mm:ss',
  46: '[h]:mm:ss',
  47: 'mm:ss.0',
  48: '##0.0E+0',
  49: '@',
};

/// The format code of a built-in number format id.
///
/// Ids 27-36 and 50-58 are locale dates; unknown ids fall back to `General`.
String builtInNumberFormat(int id) =>
    _builtIn[id] ??
    (id >= 27 && id <= 36 || id >= 50 && id <= 58 ? 'yyyy-mm-dd' : 'General');

/// Renders [value] with a spreadsheet format code.
String formatNumber(
  num value,
  String format, {
  DateSystem dateSystem = DateSystem.excel1900,
}) {
  if (!value.isFinite) return value.toString();
  if (format.isEmpty || format.toLowerCase() == 'general') {
    return formatGeneral(value);
  }
  final sections = tokenizeFormat(format);
  var index = 0;
  if (value < 0 && sections.length > 1) index = 1;
  if (value == 0 && sections.length > 2) index = 2;
  final section = sections[index];
  final sign = value < 0 && index == 0 ? '-' : '';
  if (isDateSection(section)) {
    return formatDateSection(value, section, dateSystem);
  }
  if (section.any((t) => t.kind == TokenKind.code && t.text == '@')) {
    return _withText(section, formatGeneral(value));
  }
  // "General" may be surrounded by literals; code tokens are one character.
  final plain = section
      .map((t) => t.kind == TokenKind.code ? t.text.toLowerCase() : ' ')
      .join();
  final general = plain.indexOf('general');
  if (general >= 0) {
    final rest = section.skip(general + 'general'.length);
    return [
      sign,
      ...section.take(general).map((t) => t.text),
      formatGeneral(value.abs()),
      ...rest.map((t) => t.text),
    ].join();
  }
  final body = formatNumericSection(value.abs().toDouble(), section);
  if (body == null) return formatGeneral(value);
  return body.isZero ? body.text : '$sign${body.text}';
}

/// Applies the text section (`@`) of a format to a string value.
String formatText(String value, String format) {
  final sections = tokenizeFormat(format);
  bool hasAt(List<Token> s) =>
      s.any((t) => t.kind == TokenKind.code && t.text == '@');
  if (sections.length == 4) return _withText(sections[3], value);
  return sections.length == 1 && hasAt(sections.first)
      ? _withText(sections.first, value)
      : value;
}

String _withText(List<Token> section, String value) => [
      for (final t in section)
        t.kind == TokenKind.code && t.text == '@' ? value : t.text,
    ].join();
