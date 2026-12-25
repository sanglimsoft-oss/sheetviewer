/// Reads an optional field, rejecting values of the wrong type.
T? optional<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is T) return value as T;
  throw FormatException('Field "$key" has the wrong type');
}

/// Reads a mandatory field.
T required<T>(Map<String, Object?> json, String key) =>
    optional<T>(json, key) ?? (throw FormatException('Missing field "$key"'));

/// Casts a decoded JSON value to an object.
Map<String, Object?> asObject(Object? value) => value is Map<String, Object?>
    ? value
    : throw const FormatException('Expected a JSON object');

/// Resolves an enum value by name.
T enumByName<T extends Enum>(List<T> values, String name) => values.firstWhere(
      (v) => v.name == name,
      orElse: () => throw FormatException('Unknown value "$name"'),
    );

/// Checks the schema version of a top-level document.
void checkVersion(Map<String, Object?> json) {
  if (json['version'] != 1) {
    throw const FormatException('Unsupported document version');
  }
}
