import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _opening ? null : _pick,
        icon: const Icon(Icons.folder_open),
        label: Text(tr(context, 'Open file', '파일 열기')),
      ),
      body: files == null
          ? const Center(child: CircularProgressIndicator())
          : files.isEmpty
          ? _empty(context)
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: files.length,
              itemBuilder: (context, i) => _tile(context, files[i]),
            ),
    );
  }

  Widget _empty(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 96),
        child: Column(
          children: [
            Icon(
              Icons.table_chart_outlined,
              size: 56,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              tr(context, 'No recent files', '최근 파일이 없습니다'),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                context,
                'Open .xlsx, .xlsm, .csv and .tsv files. Files stay on your '
                    'device.',
                '.xlsx, .xlsm, .csv, .tsv 파일을 엽니다. 파일은 기기 밖으로 나가지 않습니다.',
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, RecentFile file) {
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(file.openedAt);
    return ListTile(
      leading: const Icon(Icons.table_chart_outlined),
      title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        file.persistent
            ? date
            : '$date · ${tr(context, 'temporary access', '임시 접근')}',
      ),
      trailing: IconButton(
        tooltip: tr(context, 'Remove from list', '목록에서 지우기'),
        icon: const Icon(Icons.close),
        onPressed: () => ref.read(recentProvider.notifier).remove(file.token),
      ),
      onTap: _opening
          ? null
          : () => _open(
              FileRef(
                token: file.token,
                name: file.name,
                persistent: file.persistent,
                location: file.location,
              ),
            ),
    );
  }
}
