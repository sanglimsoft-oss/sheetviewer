/// Kind of a piece of a number format section.
enum TokenKind {
  /// Text copied to the output.
  literal,

  /// A character that may carry meaning, such as `0` or `y`.
  code,

  /// Bracketed elapsed time such as `[h]`.
  elapsed,
}

/// A lexical piece of a number format.
typedef Token = ({TokenKind kind, String text});

final _elapsed = RegExp(r'^(h+|m+|s+)$', caseSensitive: false);

/// Splits a format code into sections of tokens.
List<List<Token>> tokenizeFormat(String code) {
  final sections = <List<Token>>[[]];
  void add(TokenKind kind, String text) =>
      sections.last.add((kind: kind, text: text));
  var i = 0;
  while (i < code.length) {
    final c = code[i];
    if (c == '"') {
      var end = code.indexOf('"', i + 1);
      if (end < 0) end = code.length;
      add(TokenKind.literal, code.substring(i + 1, end));
      i = end + 1;
      continue;
    }
    if (c == '[') {
      final end = code.indexOf(']', i + 1);
      if (end >= 0) {
        final body = code.substring(i + 1, end);
        if (body.startsWith(r'$')) {
          // [$€-407] carries a currency symbol followed by a locale id.
          add(TokenKind.literal, body.substring(1).split('-').first);
        } else if (_elapsed.hasMatch(body)) {
          add(TokenKind.elapsed, body.toLowerCase());
        }
        i = end + 1;
        continue;
      }
    }
    if ((c == r'\' || c == '_' || c == '*') && i + 1 < code.length) {
      if (c == r'\') add(TokenKind.literal, code[i + 1]);
      if (c == '_') add(TokenKind.literal, ' ');
      i += 2;
      continue;
    }
    if (c == ';') {
      sections.add([]);
    } else {
      add(TokenKind.code, c);
    }
    i++;
  }
  return sections;
}
