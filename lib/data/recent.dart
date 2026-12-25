import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/files.dart';

/// A recently opened file and where the user was. No file content is kept.
class RecentFile {
  const RecentFile({
    required this.token,
    required this.name,
    required this.openedAt,
    this.persistent = true,
    this.location,
    this.sheet = 0,
    this.row = 0,
    this.column = 0,
  });

  factory RecentFile.fromJson(Map<String, Object?> json) => RecentFile(
    token: json['token']! as String,
    name: json['name']! as String,
    openedAt: DateTime.fromMillisecondsSinceEpoch(json['openedAt']! as int),
    persistent: json['persistent'] as bool? ?? true,
    location: json['location'] as String?,
    sheet: _index(json['sheet']),
    row: _index(json['row']),
    column: _index(json['column']),
  );

  /// A stored position; damaged values fall back to the start.
  static int _index(Object? value) =>
      value is int && value >= 0 && value < 1 << 20 ? value : 0;

  final String token;
  final String name;
  final DateTime openedAt;
  final bool persistent;
  final String? location;
  final int sheet;
  final int row;
  final int column;

  RecentFile at({required int sheet, required int row, required int column}) =>
      RecentFile(
        token: token,
        name: name,
        openedAt: openedAt,
        persistent: persistent,
        location: location,
        sheet: sheet,
        row: row,
        column: column,
      );

  Map<String, Object?> toJson() => {
    'token': token,
    'name': name,
    'openedAt': openedAt.millisecondsSinceEpoch,
    'persistent': persistent,
    if (location != null) 'location': location,
    'sheet': sheet,
    'row': row,
    'column': column,
  };
}

/// Where the recent list is kept.
abstract class RecentStore {
  Future<String?> load();
  Future<void> save(String json);
}

class FileRecentStore implements RecentStore {
  FileRecentStore(this._bridge);

  final FileBridge _bridge;

  Future<File> _file() async =>
      File('${await _bridge.storageDir()}/recent.json');

  @override
  Future<String?> load() async {
    final file = await _file();
    return file.existsSync() ? file.readAsString() : null;
  }

  @override
  Future<void> save(String json) async {
    // Replace in one step so an interrupted write cannot damage the list.
    final file = await _file();
    final next = File('${file.path}.tmp');
    await next.writeAsString(json, flush: true);
    await next.rename(file.path);
  }
}

final recentStoreProvider = Provider<RecentStore>(
  (ref) => FileRecentStore(ref.watch(fileBridgeProvider)),
);

const maxRecentFiles = 30;

/// Recent files, newest first.
class RecentNotifier extends AsyncNotifier<List<RecentFile>> {
  Future<void> _writes = Future.value();

  @override
  Future<List<RecentFile>> build() async {
    try {
      final text = await ref.watch(recentStoreProvider).load();
      if (text == null) return const [];
      final files = <RecentFile>[];
      for (final item in jsonDecode(text) as List<Object?>) {
        try {
          files.add(RecentFile.fromJson(item! as Map<String, Object?>));
        } catch (_) {
          // Skip a damaged entry and keep the others.
        }
      }
      return files;
    } catch (_) {
      // A damaged or unreadable list must not block opening files.
      return const [];
    }
  }

  Future<void> _set(List<RecentFile> files) {
    state = AsyncData(files);
    final store = ref.read(recentStoreProvider);
    final json = jsonEncode([for (final f in files) f.toJson()]);
    return _writes = _writes
        .then((_) => store.save(json))
        .catchError((Object _) {});
  }

  /// Puts [file] first and returns it with the position it was left at.
  Future<RecentFile> add(RecentFile file) async {
    final files = await future;
    bool same(RecentFile f) =>
        f.token == file.token ||
        (file.location != null && f.location == file.location);
    final old = files.where(same).firstOrNull;
    final entry = old == null
        ? file
        : file.at(sheet: old.sheet, row: old.row, column: old.column);
    final kept = [entry, ...files.where((f) => !same(f))];
    for (final extra in kept.skip(maxRecentFiles)) {
      await _release(extra.token);
    }
    await _set(kept.take(maxRecentFiles).toList());
    return entry;
  }

  /// Saves the reading position of a file that is in the list.
  Future<void> remember(
    String token, {
    required int sheet,
    required int row,
    required int column,
  }) async {
    final files = await future;
    await _set([
      for (final f in files)
        f.token == token ? f.at(sheet: sheet, row: row, column: column) : f,
    ]);
  }

  Future<void> remove(String token) async {
    final files = await future;
    await _release(token);
    await _set(files.where((f) => f.token != token).toList());
  }

  Future<void> clear() async {
    for (final f in await future) {
      await _release(f.token);
    }
    await _set(const []);
  }

  Future<void> _release(String token) async {
    try {
      await ref.read(fileBridgeProvider).release(token);
    } catch (_) {
      // Nothing to release.
    }
  }
}

final recentProvider = AsyncNotifierProvider<RecentNotifier, List<RecentFile>>(
  RecentNotifier.new,
);
