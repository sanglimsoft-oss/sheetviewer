import 'errors.dart';

/// Delimiters that [detectDelimiter] chooses from.
const List<String> csvDelimiters = [',', '\t', ';', '|'];

/// Guesses the delimiter from the first [sampleRecords] records.
///
/// The winner splits the most records into the same number of fields; a text
/// without any candidate is treated as comma separated.
String detectDelimiter(String text, {int sampleRecords = 50}) {
  var best = ',';
  var bestRecords = 0;
  var bestFields = 1;
  for (final delimiter in csvDelimiters) {
    final counts = <int, int>{};
    var records = 0;
    for (final record in _records(text, delimiter, lenient: true)) {
      if (record.length > 1) {
        counts.update(record.length, (n) => n + 1, ifAbsent: () => 1);
      }
      if (++records >= sampleRecords) break;
    }
    for (final entry in counts.entries) {
      if (entry.value > bestRecords ||
          entry.value == bestRecords && entry.key > bestFields) {
        best = delimiter;
        bestRecords = entry.value;
        bestFields = entry.key;
      }
    }
  }
  return best;
}

/// Parses delimited text following RFC 4180.
///
/// Without a [delimiter] an Excel `sep=` line is honored, then the delimiter is
/// detected. An unterminated quoted field or more than [maxFields] fields
/// throws a [SheetException].
List<List<String>> parseCsv(
  String text, {
  String? delimiter,
  int maxFields = 2000000,
}) {
  var body = text.startsWith('\uFEFF') ? text.substring(1) : text;
  var separator = delimiter;
  if (separator == null) {
    final hint = RegExp(r'^sep=(.)(\r\n|\r|\n|$)').firstMatch(body);
    if (hint != null) {
      separator = hint[1];
      body = body.substring(hint.end);
    }
  }
  separator ??= detectDelimiter(body);
  if (separator.length != 1 || '"\r\n'.contains(separator)) {
    throw ArgumentError.value(delimiter, 'delimiter');
  }
  final result = <List<String>>[];
  var fields = 0;
  for (final record in _records(body, separator)) {
    fields += record.length;
    if (fields > maxFields) {
      throw const SheetException(SheetError.tooLarge, 'Too many fields');
    }
    result.add(record);
  }
  return result;
}

Iterable<List<String>> _records(
  String text,
  String delimiter, {
  bool lenient = false,
}) sync* {
  final separator = delimiter.codeUnitAt(0);
  const quote = 0x22, cr = 0x0d, lf = 0x0a;
  var record = <String>[];
  var i = 0;
  final length = text.length;
  while (i < length) {
    final field = StringBuffer();
    if (text.codeUnitAt(i) == quote) {
      i++;
      while (true) {
        final end = text.indexOf('"', i);
        if (end < 0) {
          if (!lenient) {
            throw const SheetException(
              SheetError.corrupt,
              'Unterminated quoted field',
            );
          }
          field.write(text.substring(i));
          i = length;
          break;
        }
        field.write(text.substring(i, end));
        i = end + 1;
        if (i < length && text.codeUnitAt(i) == quote) {
          field.write('"');
          i++;
        } else {
          break;
        }
      }
    }
    // Text after a closing quote is kept rather than rejected.
    final start = i;
    while (i < length) {
      final c = text.codeUnitAt(i);
      if (c == separator || c == cr || c == lf) break;
      i++;
    }
    field.write(text.substring(start, i));
    record.add(field.toString());
    if (i >= length) break;
    final c = text.codeUnitAt(i++);
    if (c == separator) {
      if (i >= length) record.add('');
      continue;
    }
    if (c == cr && i < length && text.codeUnitAt(i) == lf) i++;
    yield record;
    record = <String>[];
  }
  if (record.isNotEmpty) yield record;
}
