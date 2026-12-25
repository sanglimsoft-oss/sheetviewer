import 'date_system.dart';
import 'sheet.dart';

/// An opened file whose sheets are read on demand.
abstract class Workbook {
  /// Sheet names and visibility, in tab order.
  List<SheetInfo> get sheets;

  /// The date system its numbers use.
  DateSystem get dateSystem;

  /// Parses a sheet without keeping it.
  Sheet readSheet(int index);

  final _cache = <int, Sheet>{};

  /// The sheet at [index], parsed on first use and then cached.
  Sheet sheet(int index) => _cache[index] ??= readSheet(index);

  /// Frees a cached sheet.
  void release(int index) => _cache.remove(index);

  /// Returns a cached sheet or parses it without caching.
  Sheet peek(int index) => _cache[index] ?? readSheet(index);
}
