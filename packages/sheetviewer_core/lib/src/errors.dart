/// Why a file could not be opened or converted.
enum SheetError {
  /// The file is password protected (OLE encrypted package).
  encrypted,

  /// The file is a legacy binary `.xls` workbook.
  legacyXls,

  /// The data is damaged or truncated.
  corrupt,

  /// The format or one of its features is not supported.
  unsupported,

  /// A size limit was exceeded.
  tooLarge,

  /// The text encoding is neither UTF-8 nor UTF-16.
  unsupportedEncoding,
}

/// A failure to read spreadsheet data, tagged with its [kind].
class SheetException implements FormatException {
  /// Creates an exception of the given [kind].
  const SheetException(this.kind, this.message);

  /// The category of the failure.
  final SheetError kind;

  @override
  final String message;

  @override
  Object? get source => null;

  @override
  int? get offset => null;

  @override
  String toString() => 'SheetException(${kind.name}): $message';
}
