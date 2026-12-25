import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A file the user chose, identified by a platform access token.
class FileRef {
  const FileRef({
    required this.token,
    required this.name,
    this.persistent = true,
    this.location,
  });

  factory FileRef.fromMap(Map<Object?, Object?> map) => FileRef(
    token: map['token']! as String,
    name: map['name']! as String,
    persistent: map['persistent'] as bool? ?? true,
    location: map['location'] as String?,
  );

  /// Android content URI or iOS bookmark.
  final String token;
  final String name;

  /// Whether the token can still be read after the app restarts.
  final bool persistent;

  /// Identifies the same file when two tokens differ, as iOS bookmarks can.
  final String? location;
}

/// System file pickers, "open with" requests and native helpers.
abstract class FileBridge {
  /// Shows the system file picker. Null when cancelled.
  Future<FileRef?> pick();

  /// Reads a file. Throws a [PlatformException] with code `gone` or
  /// `tooLarge`.
  Future<Uint8List> read(String token);

  /// Gives up the access kept for [token].
  Future<void> release(String token);

  /// The pending "open with" file, if any. Each file is returned once.
  Future<FileRef?> takeIncoming();

  /// Calls [listener] when a file arrives while the app is running.
  void onIncoming(void Function()? listener);

  /// Lets the user choose where to save. False when cancelled.
  Future<bool> save(String name, String mimeType, Uint8List bytes);

  /// Decodes Korean legacy (CP949) text, or null when it is not valid.
  Future<String?> decodeCp949(Uint8List bytes);

  /// Draws laid out pages into a PDF with the system fonts.
  Future<Uint8List> renderPdf(Map<String, Object?> document);

  /// Private directory for app settings.
  Future<String> storageDir();
}

/// [FileBridge] backed by the code in the iOS and Android projects.
class ChannelFileBridge implements FileBridge {
  static const _channel = MethodChannel('app.sheetviewer/files');

  Future<FileRef?> _ref(String method) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(method);
    return map == null ? null : FileRef.fromMap(map);
  }

  @override
  Future<FileRef?> pick() => _ref('pick');

  @override
  Future<FileRef?> takeIncoming() => _ref('takeIncoming');

  @override
  Future<Uint8List> read(String token) async =>
      (await _channel.invokeMethod<Uint8List>('read', {'token': token}))!;

  @override
  Future<void> release(String token) =>
      _channel.invokeMethod<void>('release', {'token': token});

  @override
  void onIncoming(void Function()? listener) {
    _channel.setMethodCallHandler(
      listener == null
          ? null
          : (call) async {
              if (call.method == 'incoming') listener();
            },
    );
  }

  @override
  Future<bool> save(String name, String mimeType, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'mimeType': mimeType,
        'bytes': bytes,
      }) ??
      false;

  @override
  Future<String?> decodeCp949(Uint8List bytes) =>
      _channel.invokeMethod<String>('decodeCp949', {'bytes': bytes});

  @override
  Future<Uint8List> renderPdf(Map<String, Object?> document) async =>
      (await _channel.invokeMethod<Uint8List>('renderPdf', document))!;

  @override
  Future<String> storageDir() async =>
      (await _channel.invokeMethod<String>('storageDir'))!;
}

final fileBridgeProvider = Provider<FileBridge>((ref) => ChannelFileBridge());
