import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../core/tr.dart';
import '../../data/recent.dart';
import '../../platform/files.dart';
import 'cell_details.dart';
import 'document.dart';
import 'errors.dart';
import 'goto_cell.dart';
import 'grid_layout.dart';
import 'pdf_layout.dart';
import 'sheet_grid.dart';

enum _Action {
  goTo,
  autoFit,
  freezeRow,
  freezeColumn,
  resetZoom,
  hidden,
  csv,
  pdf,
}

class ViewerPage extends ConsumerStatefulWidget {
  const ViewerPage({
    super.key,
    required this.book,
    required this.name,
    required this.token,
    this.sheet = 0,
    this.row = 0,
    this.column = 0,
  });

  final Workbook book;
  final String name;
  final String token;
  final int sheet;
  final int row;
  final int column;

  @override
  ConsumerState<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends ConsumerState<ViewerPage> {
  late final _grid = GridController(
    initial: CellRef(widget.row, widget.column),
  );
  final _query = TextEditingController();
  late final RecentNotifier _recent = ref.read(recentProvider.notifier);
  late final AppLifecycleListener _lifecycle;

  final _loaded = <int, LoadedSheet>{};
  GridLayout? _layout;
  Object? _error;
  int _index = 0;
  CellRef? _selected;
  bool _autoFit = false;
  bool? _freezeRow;
  bool? _freezeColumn;
  bool _showHidden = false;
  bool _searching = false;
  bool _busy = false;
  List<SearchHit>? _hits;
  int _hit = 0;
  int _searchRun = 0;

  Workbook get _book => widget.book;

  bool _visible(int i) => _book.sheets[i].visibility == SheetVisibility.visible;

  @override
  void initState() {
    super.initState();
    final count = _book.sheets.length;
    var index = widget.sheet < count ? widget.sheet : 0;
    if (!_visible(index)) {
      final shown = [
        for (var i = 0; i < count; i++)
          if (_visible(i)) i,
      ];
      if (shown.isNotEmpty) index = shown.first;
    }
    _recent;
    _lifecycle = AppLifecycleListener(onPause: _savePosition);
    _show(index, keepPosition: true);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _grid.dispose();
    _query.dispose();
    super.dispose();
  }

  void _savePosition() {
    _recent.remember(
      widget.token,
      sheet: _index,
      row: _grid.topLeft.row,
      column: _grid.topLeft.column,
    );
  }

  Future<void> _show(int index, {bool keepPosition = false}) async {
    setState(() {
      _index = index;
      _selected = null;
      _layout = null;
      _error = null;
    });
    if (!keepPosition) _grid.jumpTo(const CellRef(0, 0));
    try {
      final loaded = _loaded[index] ??= await loadSheet(
        ref.read(computeProvider),
        _book,
        index,
      );
      if (!mounted || _index != index) return;
      setState(() => _layout = _buildLayout(loaded));
    } catch (error) {
      if (mounted && _index == index) setState(() => _error = error);
    }
  }

  GridLayout _buildLayout(LoadedSheet loaded) => GridLayout(
    loaded.sheet,
    fitted: loaded.fitted,
    autoFit: _autoFit,
    frozenRows: switch (_freezeRow) {
      null => null,
      true => 1,
      false => 0,
    },
    frozenColumns: switch (_freezeColumn) {
      null => null,
      true => 1,
      false => 0,
    },
  );

  void _relayout() {
    final loaded = _loaded[_index];
    if (loaded != null) _layout = _buildLayout(loaded);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _search(String query) async {
    final run = ++_searchRun;
    if (query.isEmpty) {
      return setState(() {
        _busy = false;
        _hits = null;
      });
    }
    setState(() => _busy = true);
    try {
      final hits = await search(
        ref.read(computeProvider),
        _book,
        query,
        includeHidden: _showHidden,
      );
      if (!mounted || run != _searchRun) return;
      setState(() {
        _busy = false;
        _hits = hits;
        _hit = 0;
      });
      if (hits.isNotEmpty) await _goTo(0);
    } catch (error) {
      if (!mounted || run != _searchRun) return;
      setState(() => _busy = false);
      _say(errorText(context, error));
    }
  }

  Future<void> _goTo(int hit) async {
    final target = _hits![hit];
    setState(() => _hit = hit);
    if (target.sheetIndex != _index) await _show(target.sheetIndex);
    // Another tab may have been chosen while the sheet was loading.
    if (!mounted || _index != target.sheetIndex) return;
    setState(() => _selected = target.ref);
    _grid.reveal(target.ref);
  }

  void _closeSearch() {
    _searchRun++;
    setState(() {
      _searching = false;
      _busy = false;
      _hits = null;
      _query.clear();
    });
  }

  Future<void> _export(_Action action) async {
    final layout = _layout;
    if (layout == null || _busy) return;
    final bridge = ref.read(fileBridgeProvider);
    final compute = ref.read(computeProvider);
    final suffix = _book.sheets.length > 1
        ? '-${_book.sheets[_index].name}'
        : '';
    final name = exportName('${baseName(widget.name)}$suffix');
    setState(() => _busy = true);
    try {
      var truncated = false;
      final bool saved;
      if (action == _Action.csv) {
        final bytes = await csvBytes(compute, layout.sheet, _book.dateSystem);
        saved = await bridge.save('$name.csv', 'text/csv', bytes);
      } else {
        final document = await pdfDocument(compute, layout, _book.dateSystem);
        truncated = document['truncated']! as bool;
        saved = await bridge.save(
          '$name.pdf',
          'application/pdf',
          await bridge.renderPdf(document),
        );
      }
      if (mounted && saved) {
        _say(
          truncated
              ? tr(
                  context,
                  'Saved the first $maxPdfPages pages only.',
                  '앞의 $maxPdfPages쪽까지만 저장했습니다.',
                )
              : tr(context, 'Saved.', '저장했습니다.'),
        );
      }
    } catch (_) {
      if (mounted) {
        _say(tr(context, 'Could not export.', '내보내지 못했습니다.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _askCell() async {
    final layout = _layout;
    if (layout == null || layout.rowCount == 0 || layout.columnCount == 0) {
      return;
    }
    final index = _index;
    final target = await askCellRef(
      context,
      rows: layout.rowCount,
      columns: layout.columnCount,
    );
    // The sheet may have changed while the dialog was open.
    if (target == null || !mounted || _index != index) return;
    setState(() => _selected = target);
    _grid.reveal(target);
  }

  void _onAction(_Action action) {
    final layout = _layout;
    switch (action) {
      case _Action.goTo:
        _askCell();
      case _Action.autoFit:
        setState(() {
          _autoFit = !_autoFit;
          _relayout();
        });
      case _Action.freezeRow:
        setState(() {
          _freezeRow = (layout?.frozenRows ?? 0) == 0;
          _relayout();
        });
      case _Action.freezeColumn:
        setState(() {
          _freezeColumn = (layout?.frozenColumns ?? 0) == 0;
          _relayout();
        });
      case _Action.resetZoom:
        _grid.resetZoom();
      case _Action.hidden:
        setState(() => _showHidden = !_showHidden);
        if (!_showHidden && !_visible(_index)) {
          final first = List.generate(
            _book.sheets.length,
            (i) => i,
          ).where(_visible);
          if (first.isNotEmpty) _show(first.first);
        }
      case _Action.csv || _Action.pdf:
        _export(action);
    }
  }

  AppBar _searchBar() {
    final hits = _hits;
    final count = hits == null
        ? null
        : hits.isEmpty
        ? tr(context, 'No results', '결과 없음')
        : '${_hit + 1}/${hits.length}'
              '${hits.length == maxSearchHits ? '+' : ''}';
    return AppBar(
      leading: IconButton(
        tooltip: tr(context, 'Close search', '검색 닫기'),
        icon: const Icon(Icons.close),
        onPressed: _closeSearch,
      ),
      titleSpacing: 0,
      title: TextField(
        controller: _query,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: tr(context, 'Search all sheets', '모든 시트 검색'),
        ),
        onSubmitted: _search,
      ),
      bottom: count == null
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(44),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      hits!.isEmpty
                          ? count
                          : '$count · ${_book.sheets[hits[_hit].sheetIndex].name}'
                                '!${hits[_hit].ref}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: tr(context, 'Previous', '이전'),
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: hits.isEmpty
                        ? null
                        : () => _goTo((_hit - 1) % hits.length),
                  ),
                  IconButton(
                    tooltip: tr(context, 'Next', '다음'),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: hits.isEmpty
                        ? null
                        : () => _goTo((_hit + 1) % hits.length),
                  ),
                ],
              ),
            ),
    );
  }

  AppBar _titleBar() => AppBar(
    title: Text(widget.name, overflow: TextOverflow.ellipsis),
    actions: [
      PopupMenuButton<_Action>(
        onSelected: _onAction,
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _Action.goTo,
            enabled: _layout != null,
            child: Text(tr(context, 'Go to cell', '셀로 이동')),
          ),
          const PopupMenuDivider(),
          CheckedPopupMenuItem(
            value: _Action.autoFit,
            checked: _autoFit,
            child: Text(tr(context, 'Fit column widths', '열 너비 자동 맞춤')),
          ),
          CheckedPopupMenuItem(
            value: _Action.freezeRow,
            checked: (_layout?.frozenRows ?? 0) > 0,
            child: Text(tr(context, 'Freeze top rows', '머리행 고정')),
          ),
          CheckedPopupMenuItem(
            value: _Action.freezeColumn,
            checked: (_layout?.frozenColumns ?? 0) > 0,
            child: Text(tr(context, 'Freeze left columns', '머리열 고정')),
          ),
          if (List.generate(_book.sheets.length, _visible).contains(false))
            CheckedPopupMenuItem(
              value: _Action.hidden,
              checked: _showHidden,
              child: Text(tr(context, 'Show hidden sheets', '숨긴 시트 보기')),
            ),
          PopupMenuItem(
            value: _Action.resetZoom,
            child: Text(tr(context, 'Actual size', '원래 크기')),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _Action.csv,
            child: Text(tr(context, 'Export sheet as CSV', '시트를 CSV로 내보내기')),
          ),
          PopupMenuItem(
            value: _Action.pdf,
            child: Text(tr(context, 'Export sheet as PDF', '시트를 PDF로 내보내기')),
          ),
        ],
      ),
    ],
  );

  void _showDetails(CellRef cellRef) {
    final layout = _layout;
    if (layout == null) return;
    showCellDetails(
      context,
      ref: cellRef,
      cell: layout.sheet.cell(cellRef.row, cellRef.column),
      dateSystem: _book.dateSystem,
    );
  }

  Widget _sheetChips() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: SlGap.s),
    child: Row(
      children: [
        for (var i = 0; i < _book.sheets.length; i++)
          if (_showHidden || _visible(i) || i == _index)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SlGap.xs),
              child: ChoiceChip(
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    _book.sheets[i].name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                selected: i == _index,
                onSelected: (_) => _show(i),
              ),
            ),
      ],
    ),
  );

  Widget _dock() {
    final selected = _selected;
    final text = selected == null
        ? null
        : _layout?.sheet
              .cell(selected.row, selected.column)
              ?.displayText(_book.dateSystem)
              .replaceAll('\n', ' ');
    final open = selected == null ? null : () => _showDetails(selected);
    return ActionDock(
      action: ActionDot(
        icon: Icons.article_outlined,
        tooltip: tr(context, 'Cell details', '셀 내용 보기'),
        onPressed: open,
      ),
      title: selected == null
          ? tr(context, 'Tap a cell', '셀을 누르세요')
          : '$selected',
      caption: text,
      onTap: open,
      trailing: _searching
          ? null
          : IconButton(
              tooltip: tr(context, 'Search', '검색'),
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searching = true),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _savePosition();
        } else {
          _closeSearch();
        }
      },
      child: Scaffold(
        appBar: _searching ? _searchBar() : _titleBar(),
        bottomNavigationBar: _dock(),
        body: Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            _sheetChips(),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(SlGap.xl),
                        child: Text(
                          errorText(context, _error!),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : layout == null
                  ? const Center(child: CircularProgressIndicator())
                  : SheetGrid(
                      layout: layout,
                      controller: _grid,
                      dateSystem: _book.dateSystem,
                      selected: _selected,
                      onTapCell: (cellRef) {
                        setState(() => _selected = cellRef);
                        _showDetails(cellRef);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
