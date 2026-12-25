import 'json.dart';

/// Horizontal alignment of cell text.
enum HorizontalAlignment {
  /// Depends on the value type.
  general,

  /// Left aligned.
  left,

  /// Centered.
  center,

  /// Right aligned.
  right,

  /// Justified or distributed.
  justify,

  /// Repeated to fill the cell.
  fill,
}

/// Vertical alignment of cell text.
enum VerticalAlignment {
  /// Top.
  top,

  /// Middle.
  center,

  /// Bottom, the spreadsheet default.
  bottom,
}

/// The basic formatting of a cell. Colors are `0xAARRGGBB`.
final class CellStyle {
  /// Creates a style; all arguments default to an unformatted cell.
  const CellStyle({
    this.bold = false,
    this.italic = false,
    this.wrap = false,
    this.textColor,
    this.fillColor,
    this.horizontal = HorizontalAlignment.general,
    this.vertical = VerticalAlignment.bottom,
    this.numberFormat = 'General',
  });

  /// Reads a style written by [toJson].
  factory CellStyle.fromJson(Map<String, Object?> json) => CellStyle(
        bold: optional<bool>(json, 'bold') ?? false,
        italic: optional<bool>(json, 'italic') ?? false,
        wrap: optional<bool>(json, 'wrap') ?? false,
        textColor: optional<int>(json, 'textColor'),
        fillColor: optional<int>(json, 'fillColor'),
        horizontal: enumByName(
          HorizontalAlignment.values,
          optional<String>(json, 'horizontal') ?? 'general',
        ),
        vertical: enumByName(
          VerticalAlignment.values,
          optional<String>(json, 'vertical') ?? 'bottom',
        ),
        numberFormat: optional<String>(json, 'numberFormat') ?? 'General',
      );

  /// Bold font.
  final bool bold;

  /// Italic font.
  final bool italic;

  /// Text wraps inside the cell.
  final bool wrap;

  /// Font color, or null for the default.
  final int? textColor;

  /// Background color, or null for none.
  final int? fillColor;

  /// Horizontal alignment.
  final HorizontalAlignment horizontal;

  /// Vertical alignment.
  final VerticalAlignment vertical;

  /// Spreadsheet number format code.
  final String numberFormat;

  /// Returns a copy with the given fields replaced.
  CellStyle copyWith({
    bool? bold,
    bool? italic,
    bool? wrap,
    int? textColor,
    int? fillColor,
    HorizontalAlignment? horizontal,
    VerticalAlignment? vertical,
    String? numberFormat,
  }) =>
      CellStyle(
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        wrap: wrap ?? this.wrap,
        textColor: textColor ?? this.textColor,
        fillColor: fillColor ?? this.fillColor,
        horizontal: horizontal ?? this.horizontal,
        vertical: vertical ?? this.vertical,
        numberFormat: numberFormat ?? this.numberFormat,
      );

  /// Serializes the non-default fields.
  Map<String, Object?> toJson() => {
        if (bold) 'bold': true,
        if (italic) 'italic': true,
        if (wrap) 'wrap': true,
        if (textColor != null) 'textColor': textColor,
        if (fillColor != null) 'fillColor': fillColor,
        if (horizontal != HorizontalAlignment.general)
          'horizontal': horizontal.name,
        if (vertical != VerticalAlignment.bottom) 'vertical': vertical.name,
        if (numberFormat != 'General') 'numberFormat': numberFormat,
      };

  @override
  bool operator ==(Object other) =>
      other is CellStyle &&
      other.bold == bold &&
      other.italic == italic &&
      other.wrap == wrap &&
      other.textColor == textColor &&
      other.fillColor == fillColor &&
      other.horizontal == horizontal &&
      other.vertical == vertical &&
      other.numberFormat == numberFormat;

  @override
  int get hashCode => Object.hash(
        bold,
        italic,
        wrap,
        textColor,
        fillColor,
        horizontal,
        vertical,
        numberFormat,
      );
}
