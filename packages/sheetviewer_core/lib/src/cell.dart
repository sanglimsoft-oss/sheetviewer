import 'date_system.dart';
import 'json.dart';
import 'number_format.dart';
import 'style.dart';

/// The kind of value a cell holds.
enum CellType {
  /// No value; the cell may still be styled.
  empty,

  /// A number, including dates and times.
  number,

  /// Text.
  text,

  /// `TRUE` or `FALSE`.
  boolean,

  /// An error code such as `#DIV/0!`.
  error,
}

/// One immutable cell.
final class Cell {
  const Cell._(this.type, this.value, this.style, this.formula);

  /// A cell without a value.
  const Cell.empty({CellStyle style = const CellStyle(), String? formula})
      : this._(CellType.empty, null, style, formula);

  /// A numeric cell.
  const Cell.number(
    num value, {
    CellStyle style = const CellStyle(),
    String? formula,
  }) : this._(CellType.number, value, style, formula);

  /// A text cell.
  const Cell.text(
    String value, {
    CellStyle style = const CellStyle(),
    String? formula,
  }) : this._(CellType.text, value, style, formula);

  /// A boolean cell.
  const Cell.boolean(
    bool value, {
    CellStyle style = const CellStyle(),
    String? formula,
  }) : this._(CellType.boolean, value, style, formula);

  /// An error cell.
  const Cell.error(
    String code, {
    CellStyle style = const CellStyle(),
    String? formula,
  }) : this._(CellType.error, code, style, formula);

  /// Reads a cell written by [toJson].
  factory Cell.fromJson(Map<String, Object?> json) {
    final type = enumByName(CellType.values, required<String>(json, 'type'));
    final value = json['value'];
    final valid = switch (type) {
      CellType.empty => value == null,
      CellType.number => value is num,
      CellType.text || CellType.error => value is String,
      CellType.boolean => value is bool,
    };
    if (!valid) throw const FormatException('Cell value does not match type');
    final style = json['style'];
    return Cell._(
      type,
      value,
      style == null ? const CellStyle() : CellStyle.fromJson(asObject(style)),
      optional<String>(json, 'formula'),
    );
  }

  /// Value kind.
  final CellType type;

  /// A `num`, `String`, `bool` or null, matching [type].
  final Object? value;

  /// Formatting.
  final CellStyle style;

  /// Formula text without the leading `=`; [value] is its saved result.
  final String? formula;

  /// The text a spreadsheet would show for this cell.
  String displayText([DateSystem dateSystem = DateSystem.excel1900]) =>
      switch (value) {
        final num n => formatNumber(
            n,
            style.numberFormat,
            dateSystem: dateSystem,
          ),
        final bool b => b ? 'TRUE' : 'FALSE',
        final String s =>
          type == CellType.text ? formatText(s, style.numberFormat) : s,
        _ => '',
      };

  /// Returns a copy with another style or formula.
  Cell copyWith({CellStyle? style, String? formula}) =>
      Cell._(type, value, style ?? this.style, formula ?? this.formula);

  /// Serializes the cell.
  Map<String, Object?> toJson() => {
        'type': type.name,
        if (value != null) 'value': value,
        if (style != const CellStyle()) 'style': style.toJson(),
        if (formula != null) 'formula': formula,
      };

  @override
  bool operator ==(Object other) =>
      other is Cell &&
      other.type == type &&
      other.value == value &&
      other.style == style &&
      other.formula == formula;

  @override
  int get hashCode => Object.hash(type, value, style, formula);
}
