/// Upper bounds that protect against zip bombs and oversized input.
final class OpenLimits {
  /// Creates a set of limits.
  const OpenLimits({
    this.maxFileBytes = 64 * 1024 * 1024,
    this.maxPartBytes = 128 * 1024 * 1024,
    this.maxTotalBytes = 256 * 1024 * 1024,
    this.maxCells = 2000000,
  });

  /// Largest accepted input file.
  final int maxFileBytes;

  /// Largest uncompressed size of a single zip entry.
  final int maxPartBytes;

  /// Largest sum of the declared uncompressed sizes of all zip entries.
  final int maxTotalBytes;

  /// Largest number of stored cells in one sheet.
  final int maxCells;
}
