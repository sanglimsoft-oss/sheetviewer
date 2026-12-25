import 'format_tokens.dart';

/// Renders a number the way the `General` format does.
String formatGeneral(num value) {
  if (value == 0) return '0';
  if (!value.isFinite) return value.toString();
  final magnitude = value.abs();
  if (magnitude >= 1e11 || magnitude < 1e-9) {
    final parts = value.toStringAsExponential(5).split('e');
    final exponent = int.parse(parts[1]);
    final digits = exponent.abs().toString().padLeft(2, '0');
    return '${_trimZeros(parts[0])}E${exponent < 0 ? '-' : '+'}$digits';
  }
  // Eleven significant digits is what an unformatted cell shows.
  final integerDigits = magnitude < 1 ? 1 : magnitude.floor().toString().length;
  final places = (11 - integerDigits).clamp(0, 10);
  final rounded = roundDecimal(magnitude.toDouble(), places);
  final text = _trimZeros(
    places == 0 ? rounded.integer : '${rounded.integer}.${rounded.fraction}',
  );
  return value < 0 && text != '0' ? '-$text' : text;
}

String _trimZeros(String text) =>
    text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;

/// Rounds half up on the 15 digit decimal form, as spreadsheets do, so that
/// 1.005 becomes 1.01 despite its binary value being slightly smaller.
({String integer, String fraction}) roundDecimal(double value, int places) {
  final parts = value.abs().toStringAsExponential(14).split('e');
  var digits = BigInt.parse(parts[0].replaceAll('.', ''));
  // value = digits * 10^(exponent - 14)
  final shift = int.parse(parts[1]) - 14 + places;
  if (shift >= 0) {
    digits *= BigInt.from(10).pow(shift);
  } else {
    final divisor = BigInt.from(10).pow(-shift);
    digits = (digits + divisor ~/ BigInt.two) ~/ divisor;
  }
  final text = digits.toString().padLeft(places + 1, '0');
  final cut = text.length - places;
  return (integer: text.substring(0, cut), fraction: text.substring(cut));
}

bool _isPlaceholder(Token t) =>
    t.kind == TokenKind.code &&
    (t.text == '0' || t.text == '#' || t.text == '?');

bool _is(Token t, String c) => t.kind == TokenKind.code && t.text == c;

/// Formats a non-negative value with a numeric section. Returns null for
/// layouts that are not supported, such as fractions.
({String text, bool isZero})? formatNumericSection(
  double value,
  List<Token> tokens,
) {
  final first = tokens.indexWhere(_isPlaceholder);
  if (first < 0) {
    // A section made of literals only, such as "-" for zero.
    return (text: tokens.map((t) => t.text).join(), isZero: false);
  }
  final last = tokens.lastIndexWhere(_isPlaceholder);
  if (tokens.sublist(first, last).any((t) => _is(t, '/'))) return null;

  var percent = 0;
  for (final t in tokens) {
    if (_is(t, '%')) percent++;
  }
  var scaled = value;
  for (var i = 0; i < percent; i++) {
    scaled *= 100;
  }
  // Commas directly after the last placeholder divide by a thousand each.
  var end = last + 1;
  while (end < tokens.length && _is(tokens[end], ',')) {
    scaled /= 1000;
    end++;
  }

  var suffix = tokens.sublist(end);
  var body = tokens.sublist(0, last + 1);
  String? exponentText;
  final e = body.indexWhere((t) => _is(t, 'E') || _is(t, 'e'));
  if (e >= 0 && e + 1 < body.length) {
    final plus = _is(body[e + 1], '+');
    final width = body.sublist(e + 1).where(_isPlaceholder).length;
    body = body.sublist(0, e);
    final dot = body.indexWhere((t) => _is(t, '.'));
    final step = body
        .sublist(0, dot < 0 ? body.length : dot)
        .where(_isPlaceholder)
        .length
        .clamp(1, 15);
    var exponent = 0;
    if (scaled != 0) {
      final base = int.parse(scaled.toStringAsExponential(14).split('e')[1]);
      exponent = (base / step).floor() * step;
      final unscaled = scaled;
      scaled = unscaled / _pow10(exponent);
      // Rounding can add a digit: 9.9999 shown as 10.00 must become 1.00.
      final places = dot < 0
          ? 0
          : body.sublist(dot + 1).where(_isPlaceholder).length.clamp(0, 30);
      if (roundDecimal(scaled, places).integer.length > step) {
        exponent += step;
        scaled = unscaled / _pow10(exponent);
      }
    }
    final sign = exponent < 0 ? '-' : (plus ? '+' : '');
    exponentText = 'E$sign${exponent.abs().toString().padLeft(width, '0')}';
  }

  final dot = body.indexWhere((t) => _is(t, '.'));
  final integerTokens = dot < 0 ? body : body.sublist(0, dot);
  final fractionTokens = dot < 0 ? const <Token>[] : body.sublist(dot + 1);
  final places = fractionTokens.where(_isPlaceholder).length.clamp(0, 30);
  final rounded = roundDecimal(scaled, places);

  final integer = _fillInteger(integerTokens, rounded.integer);
  final out = StringBuffer(integer);
  if (dot >= 0) out.write('.');
  // Trailing zeros are dropped for '#' and blanked for '?'.
  final significant = rounded.fraction.replaceFirst(RegExp(r'0+$'), '').length;
  var used = 0;
  for (final t in fractionTokens) {
    if (!_isPlaceholder(t)) {
      out.write(t.text);
      continue;
    }
    if (used >= rounded.fraction.length) continue;
    if (used < significant || t.text == '0') {
      out.write(rounded.fraction[used]);
    } else if (t.text == '?') {
      out.write(' ');
    }
    used++;
  }
  if (exponentText != null) out.write(exponentText);
  out.write(suffix.map((t) => t.text).join());
  final isZero = !'${rounded.integer}${rounded.fraction}'.contains(
    RegExp('[1-9]'),
  );
  return (text: out.toString(), isZero: isZero);
}

double _pow10(int exponent) => double.parse('1e$exponent');

/// Places digits into the integer placeholders from right to left.
String _fillInteger(List<Token> tokens, String value) {
  final first = tokens.indexWhere(_isPlaceholder);
  if (first < 0) return tokens.map((t) => t.text).join();
  final grouped = tokens.skip(first).any((t) => _is(t, ','));
  var digits = value == '0' ? '' : value;
  final out = <String>[];
  var count = 0;
  void push(String c) {
    if (grouped && c != ' ' && count > 0 && count % 3 == 0) out.add(',');
    out.add(c);
    count++;
  }

  for (var i = tokens.length - 1; i >= first; i--) {
    final t = tokens[i];
    if (_isPlaceholder(t)) {
      if (digits.isNotEmpty) {
        push(digits[digits.length - 1]);
        digits = digits.substring(0, digits.length - 1);
      } else if (t.text == '0') {
        push('0');
      } else if (t.text == '?') {
        push(' ');
      }
      if (i == first) {
        while (digits.isNotEmpty) {
          push(digits[digits.length - 1]);
          digits = digits.substring(0, digits.length - 1);
        }
      }
    } else if (!_is(t, ',')) {
      out.add(t.text);
    }
  }
  return [
    ...tokens.take(first).map((t) => t.text),
    ...out.reversed,
  ].join();
}
