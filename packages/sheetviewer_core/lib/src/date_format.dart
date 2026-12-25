import 'date_system.dart';
import 'format_tokens.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _days = [
  'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', //
  'Saturday',
];

const _dateLetters = 'ymdhs';

/// Whether a format section describes a date or a time.
bool isDateSection(List<Token> tokens) => tokens.any(
      (t) =>
          t.kind == TokenKind.elapsed ||
          t.kind == TokenKind.code &&
              _dateLetters.contains(t.text.toLowerCase()),
    );

/// Groups runs of the same date letter and recognizes AM/PM markers.
List<Token> _fields(List<Token> tokens) {
  final result = <Token>[];
  var i = 0;
  String at(int j) => j < tokens.length && tokens[j].kind == TokenKind.code
      ? tokens[j].text.toLowerCase()
      : '';
  String take(int n) => [for (var j = i; j < i + n; j++) at(j)].join();
  while (i < tokens.length) {
    final c = at(i);
    if (c == 'a' && (take(5) == 'am/pm' || take(3) == 'a/p')) {
      final length = take(5) == 'am/pm' ? 5 : 3;
      result.add((kind: TokenKind.code, text: take(length)));
      i += length;
    } else if (c.isNotEmpty && (_dateLetters.contains(c) || c == '0')) {
      var n = 1;
      while (at(i + n) == c) {
        n++;
      }
      result.add((kind: TokenKind.code, text: c * n));
      i += n;
    } else {
      result.add(tokens[i]);
      i++;
    }
  }
  return result;
}

/// Formats a date serial, or returns `########` when it is out of range.
String formatDateSection(num serial, List<Token> tokens, DateSystem system) {
  final fields = _fields(tokens);
  var fraction = 0;
  for (var i = 1; i < fields.length; i++) {
    if (fields[i - 1].text == '.' && fields[i].text.startsWith('0')) {
      fraction = fields[i].text.length.clamp(0, 3);
    }
  }
  final precision = const [1000, 100, 10, 1][fraction];
  final date = serialToDate(
    serial,
    system: system,
    precisionMillis: precision,
  );
  if (date == null) return '########';
  final total = (serial * 86400000 / precision).round() * precision;
  final twelveHour = fields.any(
    (t) => t.kind == TokenKind.code && (t.text == 'am/pm' || t.text == 'a/p'),
  );

  // "m" means minutes when it follows hours or precedes seconds.
  final letters = [
    for (var i = 0; i < fields.length; i++)
      if (fields[i].kind == TokenKind.elapsed ||
          fields[i].kind == TokenKind.code &&
              RegExp(r'^[ymdhs]').hasMatch(fields[i].text))
        i,
  ];
  final minutes = <int>{
    for (var k = 0; k < letters.length; k++)
      if (fields[letters[k]].text.startsWith('m') &&
          (k > 0 && fields[letters[k - 1]].text.startsWith('h') ||
              k + 1 < letters.length &&
                  fields[letters[k + 1]].text.startsWith('s')))
        letters[k],
  };

  String pad(int value, int width) => value.toString().padLeft(width, '0');
  final out = StringBuffer();
  for (var i = 0; i < fields.length; i++) {
    final (:kind, :text) = fields[i];
    final n = text.length;
    if (kind == TokenKind.literal) {
      out.write(text);
    } else if (kind == TokenKind.elapsed) {
      final unit = switch (text[0]) {
        'h' => 3600000,
        'm' => 60000,
        _ => 1000,
      };
      out.write(pad(total ~/ unit, n));
    } else if (text == 'am/pm') {
      out.write(date.hour < 12 ? 'AM' : 'PM');
    } else if (text == 'a/p') {
      out.write(date.hour < 12 ? 'A' : 'P');
    } else if (text.startsWith('y')) {
      out.write(n <= 2 ? pad(date.year % 100, 2) : pad(date.year, 4));
    } else if (text.startsWith('m')) {
      final name = _months[date.month - 1];
      out.write(
        minutes.contains(i)
            ? pad(date.minute, n.clamp(1, 2))
            : switch (n) {
                1 || 2 => pad(date.month, n),
                3 => name.substring(0, 3),
                5 => name.substring(0, 1),
                _ => name,
              },
      );
    } else if (text.startsWith('d')) {
      out.write(switch (n) {
        1 || 2 => pad(date.day, n),
        3 => _days[date.weekday].substring(0, 3),
        _ => _days[date.weekday],
      });
    } else if (text.startsWith('h')) {
      final hour = twelveHour ? (date.hour + 11) % 12 + 1 : date.hour;
      out.write(pad(hour, n.clamp(1, 2)));
    } else if (text.startsWith('s')) {
      out.write(pad(date.second, n.clamp(1, 2)));
    } else if (text.startsWith('0') && i > 0 && fields[i - 1].text == '.') {
      out.write(pad(date.millisecond, 3).substring(0, fraction));
    } else {
      out.write(text);
    }
  }
  return out.toString();
}
