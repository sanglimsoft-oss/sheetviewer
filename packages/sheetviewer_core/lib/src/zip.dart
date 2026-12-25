import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'errors.dart';
import 'limits.dart';

typedef _Entry = ({
  int method,
  int flags,
  int crc,
  int compressed,
  int size,
  int offset,
});

const _corrupt = SheetException(SheetError.corrupt, 'Damaged zip archive');
const _tooLarge = SheetException(
  SheetError.tooLarge,
  'Uncompressed data exceeds the limit',
);

/// A zip reader that inflates entries on demand and never past their
/// declared, limit-checked size.
class ZipReader {
  /// Reads the central directory of [bytes].
  ZipReader(this._bytes, OpenLimits limits)
      : _data = ByteData.sublistView(_bytes) {
    var end = _bytes.length - 22;
    final stop = end - 0xffff;
    while (end >= 0 && end >= stop && _u32(end) != 0x06054b50) {
      end--;
    }
    if (end < 0 || end < stop) throw _corrupt;
    final count = _u16(end + 10);
    var at = _u32(end + 16);
    if (count == 0xffff || at == 0xffffffff) {
      throw const SheetException(SheetError.unsupported, 'Zip64 archive');
    }
    var total = 0;
    for (var i = 0; i < count; i++) {
      if (_u32(at) != 0x02014b50) throw _corrupt;
      final nameLength = _u16(at + 28);
      final size = _u32(at + 24);
      total += size;
      if (size > limits.maxPartBytes || total > limits.maxTotalBytes) {
        throw _tooLarge;
      }
      final name =
          utf8.decode(_slice(at + 46, nameLength), allowMalformed: true);
      _entries[name] = (
        method: _u16(at + 10),
        flags: _u16(at + 8),
        crc: _u32(at + 16),
        compressed: _u32(at + 20),
        size: size,
        offset: _u32(at + 42),
      );
      at += 46 + nameLength + _u16(at + 30) + _u16(at + 32);
    }
  }

  final Uint8List _bytes;
  final ByteData _data;
  final _entries = <String, _Entry>{};

  /// Whether an entry called [name] exists.
  bool contains(String name) => _entries.containsKey(name);

  /// Inflates an entry, or returns null if there is none.
  Uint8List? read(String name) {
    final entry = _entries[name];
    if (entry == null) return null;
    if (entry.flags & 1 != 0) {
      throw const SheetException(SheetError.encrypted, 'Encrypted zip entry');
    }
    final at = entry.offset;
    if (_u32(at) != 0x04034b50) throw _corrupt;
    final start = at + 30 + _u16(at + 26) + _u16(at + 28);
    final raw = _slice(start, entry.compressed);
    final Uint8List result;
    switch (entry.method) {
      case 0:
        result = raw;
      case 8:
        final output = _CappedOutput(entry.size);
        try {
          Inflate.stream(InputMemoryStream(raw), output: output);
        } on ArchiveException {
          throw _corrupt;
        } on RangeError {
          throw _corrupt;
        }
        result = output.getBytes();
      default:
        throw const SheetException(
          SheetError.unsupported,
          'Unsupported zip compression',
        );
    }
    if (result.length != entry.size || getCrc32(result) != entry.crc) {
      throw _corrupt;
    }
    return result;
  }

  int _u16(int at) => at < 0 || at + 2 > _bytes.length
      ? throw _corrupt
      : _data.getUint16(at, Endian.little);

  int _u32(int at) => at < 0 || at + 4 > _bytes.length
      ? throw _corrupt
      : _data.getUint32(at, Endian.little);

  Uint8List _slice(int start, int length) => start + length > _bytes.length
      ? throw _corrupt
      : Uint8List.sublistView(_bytes, start, start + length);
}

/// Output that fails as soon as inflation passes the declared size.
class _CappedOutput extends OutputMemoryStream {
  _CappedOutput(this.cap) : super(size: cap < 1 << 20 ? cap + 1 : 1 << 20);

  final int cap;

  void _reserve(int count) {
    if (length + count > cap) throw _corrupt;
  }

  @override
  void writeByte(int value) {
    _reserve(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _reserve(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _reserve(stream.length);
    super.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _reserve(count);
    super.writeBackReference(distance, count);
  }
}
