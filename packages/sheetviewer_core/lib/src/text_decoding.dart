import 'dart:convert';
import 'dart:typed_data';

import 'errors.dart';

/// Decodes UTF-8 (with or without BOM) or UTF-16 text.
///
/// Throws a [SheetException] of kind [SheetError.unsupportedEncoding] for
/// other encodings such as CP949, instead of producing garbled text.
String decodeText(Uint8List bytes) {
  const failure = SheetException(
    SheetError.unsupportedEncoding,
    'Only UTF-8 and UTF-16 text can be read',
  );
  bool startsWith(List<int> mark) =>
      bytes.length >= mark.length &&
      Iterable<int>.generate(mark.length).every((i) => bytes[i] == mark[i]);
  if (startsWith([0xff, 0xfe])) return _utf16(bytes, 2, Endian.little);
  if (startsWith([0xfe, 0xff])) return _utf16(bytes, 2, Endian.big);
  // UTF-16 without BOM: ASCII characters leave every other byte zero.
  final sample = bytes.length < 512 ? bytes.length & ~1 : 512;
  var even = 0;
  var odd = 0;
  for (var i = 0; i < sample; i++) {
    if (bytes[i] == 0) i.isEven ? even++ : odd++;
  }
  if (odd > sample ~/ 4 && even == 0) return _utf16(bytes, 0, Endian.little);
  if (even > sample ~/ 4 && odd == 0) return _utf16(bytes, 0, Endian.big);
  if (even + odd > 0) throw failure;
  try {
    final start = startsWith([0xef, 0xbb, 0xbf]) ? 3 : 0;
    return utf8.decode(Uint8List.sublistView(bytes, start));
  } on FormatException {
    throw failure;
  }
}

String _utf16(Uint8List bytes, int start, Endian endian) {
  if ((bytes.length - start).isOdd) {
    throw const SheetException(SheetError.corrupt, 'Truncated UTF-16 text');
  }
  final data = ByteData.sublistView(bytes, start);
  return String.fromCharCodes([
    for (var i = 0; i < data.lengthInBytes; i += 2) data.getUint16(i, endian),
  ]);
}
