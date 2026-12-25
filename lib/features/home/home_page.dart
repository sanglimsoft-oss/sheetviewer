import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../core/app_info.dart';
import '../../core/tr.dart';
import '../../data/recent.dart';
import '../../platform/files.dart';
import '../settings/settings_page.dart';
import '../viewer/document.dart';
import '../viewer/errors.dart';
import '../viewer/viewer_page.dart';

/// Recent files and the button that opens a new one.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late final FileBridge _bridge = ref.read(fileBridgeProvider);
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _bridge.onIncoming(_openIncoming);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openIncoming());
  }

  @override
  void dispose() {
    _bridge.onIncoming(null);
    super.dispose();
  }

  Future<void> _openIncoming() async {
    // While another file loads, leave the new one with the platform; [_open]
    // asks again when it is done.
    if (!mounted || _opening) return;
    final FileRef? file;
    try {
      file = await _bridge.takeIncoming();
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
    if (file == null || !mounted) return;
    // Leave whatever is on screen before showing the new file.
    Navigator.of(context).popUntil((route) => route.isFirst);
    await _open(file);
  }

  Future<void> _pick() async {
    try {
      final file = await _bridge.pick();
      if (file != null && mounted) await _open(file);
    } catch (error) {
      if (mounted) await _showError(error);
    }
  }

  Future<void> _open(FileRef file) async {
    if (_opening) return;
    setState(() => _opening = true);
    final Workbook book;
    final RecentFile entry;
    try {
      final bytes = await _bridge.read(file.token);
      book = await openDocument(
        ref.read(computeProvider),
        _bridge,
        bytes,
        file.name,
      );
      if (!mounted) return;
      entry = await ref
          .read(recentProvider.notifier)
          .add(
            RecentFile(
              token: file.token,
              name: file.name,
              openedAt: DateTime.now(),
              persistent: file.persistent,
              location: file.location,
            ),
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _opening = false);
      final gone = error is PlatformException && error.code == 'gone';
      if (gone) await ref.read(recentProvider.notifier).remove(file.token);
      if (mounted) await _showError(error, name: file.name);
      await _openIncoming();
      return;
    }
    if (!mounted) return;
    // Cleared here and not after the viewer closes, so that a file opened from
    // another app in the meantime keeps its own progress state.
    setState(() => _opening = false);
    final closed = Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerPage(
          book: book,
          name: file.name,
          token: file.token,
          sheet: entry.sheet,
          row: entry.row,
          column: entry.column,
        ),
      ),
    );
    await _openIncoming();
    await closed;
  }

  Future<void> _showError(Object error, {String? name}) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(name ?? tr(context, 'Cannot open', '열 수 없음')),
      content: Text(errorText(context, error)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr(context, 'OK', '확인')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(recentProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, AppInfo.nameEn, AppInfo.nameKo)),
        actions: [
          IconButton(
            tooltip: tr(context, 'Settings', '설정'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
        bottom: _opening
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: files == null
          ? const Center(child: CircularProgressIndicator())
          : files.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(SlGap.xl),
                child: Text(
                  tr(context, 'No recent files', '최근 파일이 없습니다'),
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(SlGap.m),
              gridDelegate: tileGrid(context, captions: true),
              itemCount: files.length,
              itemBuilder: (context, i) => _tile(context, files[i]),
            ),
      bottomNavigationBar: ActionDock(
        action: ActionDot(
          icon: Icons.folder_open,
          tooltip: tr(context, 'Open file', '파일 열기'),
          onPressed: _opening ? null : _pick,
        ),
        title: tr(context, 'Open file', '파일 열기'),
        caption: '.xlsx · .xlsm · .csv · .tsv',
        onTap: _opening ? null : _pick,
        trailing: files == null || files.isEmpty
            ? null
            : IconButton(
                tooltip: tr(context, 'Open last file', '이어 보기'),
                icon: const Icon(Icons.history),
                onPressed: _opening ? null : () => _openRecent(files.first),
              ),
      ),
    );
  }

  Future<void> _openRecent(RecentFile file) => _open(
    FileRef(
      token: file.token,
      name: file.name,
      persistent: file.persistent,
      location: file.location,
    ),
  );

  Widget _tile(BuildContext context, RecentFile file) {
    final date = MaterialLocalizations.of(context)
        .formatShortMonthDay(file.openedAt);
    return Stack(
      fit: StackFit.expand,
      children: [
        SlTile(
          icon: Icons.table_chart_outlined,
          label: file.name,
          caption: file.persistent
              ? date
              : '${tr(context, 'temporary access', '임시 접근')} · $date',
          onTap: _opening ? null : () => _openRecent(file),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: IconButton(
            tooltip: tr(context, 'Remove from list', '목록에서 지우기'),
            icon: const Icon(Icons.close),
            onPressed: () =>
                ref.read(recentProvider.notifier).remove(file.token),
          ),
        ),
      ],
    );
  }
}
