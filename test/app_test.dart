import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheetviewer/app.dart';
import 'package:sheetviewer/data/recent.dart';
import 'package:sheetviewer/features/viewer/document.dart';
import 'package:sheetviewer/features/viewer/grid_layout.dart';
import 'package:sheetviewer/features/viewer/pdf_layout.dart';
import 'package:sheetviewer/features/viewer/sheet_grid.dart';
import 'package:sheetviewer/platform/files.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

class FakeBridge implements FileBridge {
  FakeBridge(this.content, {this.name = 'sales.csv'});

  final String content;
  final String name;
  String? readError;
  FileRef? incoming;
  final saved = <String>[];

  @override
  Future<FileRef?> pick() async => FileRef(token: 't', name: name);

  @override
  Future<Uint8List> read(String token) async {
    final error = readError;
    if (error != null) throw PlatformException(code: error);
    return utf8.encode(content);
  }

  @override
  Future<void> release(String token) async {}

  @override
  Future<FileRef?> takeIncoming() async {
    final file = incoming;
    incoming = null;
    return file;
  }

  @override
  void onIncoming(void Function()? listener) {}

  @override
  Future<bool> save(String name, String mimeType, Uint8List bytes) async {
    saved.add(name);
    return true;
  }

  @override
  Future<String?> decodeCp949(Uint8List bytes) async => null;

  @override
  Future<Uint8List> renderPdf(Map<String, Object?> document) async =>
      Uint8List(1);

  @override
  Future<String> storageDir() async => '';
}

class MemoryStore implements RecentStore {
  String? json;

  @override
  Future<String?> load() async => json;

  @override
  Future<void> save(String value) async => json = value;
}

Widget app(FakeBridge bridge, MemoryStore store) => ProviderScope(
  overrides: [
    fileBridgeProvider.overrideWithValue(bridge),
    recentStoreProvider.overrideWithValue(store),
    computeProvider.overrideWithValue(<T>(work) async => await work()),
  ],
  child: const App(),
);

void small(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const csv = 'item,price\napple,1200\nbanana,800';

void main() {
  testWidgets('opens a file, shows a cell, searches and keeps it in recents', (
    tester,
  ) async {
    small(tester);
    final bridge = FakeBridge(csv);
    final store = MemoryStore();
    await tester.pumpWidget(app(bridge, store));
    await tester.pumpAndSettle();
    expect(find.text('No recent files'), findsOneWidget);

    await tester.tap(find.text('Open file'));
    await tester.pumpAndSettle();
    expect(find.byType(SheetGrid), findsOneWidget);

    // The first data cell, below the column letters.
    await tester.tapAt(
      tester.getTopLeft(find.byType(SheetGrid)) + const Offset(40, 36),
    );
    await tester.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inSheet('A1'), findsOneWidget);
    expect(inSheet('item'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'banana');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('1/1'), findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.adaptive.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export sheet as CSV'));
    await tester.pumpAndSettle();
    expect(bridge.saved, ['sales.csv']);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('sales.csv'), findsOneWidget);
    expect(store.json, contains('sales.csv'));
    expect(store.json, isNot(contains('banana')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains a file that cannot be read on a small Korean screen', (
    tester,
  ) async {
    small(tester);
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final name = '아주 긴 파일 이름 ' * 20;
    final bridge = FakeBridge(csv, name: '$name.csv')..readError = 'gone';
    await tester.pumpWidget(app(bridge, MemoryStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('파일 열기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('파일을 더 읽을 수 없습니다'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens an incoming file with long names without overflow', (
    tester,
  ) async {
    small(tester);
    final long = 'A very long header that will not fit ' * 5;
    final bridge = FakeBridge('$long,b\n1,2', name: '$long.csv')
      ..incoming = FileRef(token: 'i', name: '$long.csv');
    await tester.pumpWidget(app(bridge, MemoryStore()));
    await tester.pumpAndSettle();
    expect(find.byType(SheetGrid), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('restores the position after a restart from a damaged list', (
    tester,
  ) async {
    small(tester);
    final rows = [for (var i = 0; i < 100; i++) 'r$i,$i'].join('\n');
    final store = MemoryStore()
      ..json =
          '[5,{"token":"t","name":"sales.csv","openedAt":0,'
          '"sheet":-3,"row":40,"column":-1}]';
    await tester.pumpWidget(app(FakeBridge(rows), store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sales.csv'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.json, contains('"sheet":0,"row":40,"column":0'));

    // Picking the same file again keeps the position.
    await tester.tap(find.text('Open file'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.json, contains('"row":40'));
    expect(tester.takeException(), isNull);
  });

  test('layout finds cells under frozen panes and merged areas', () {
    final layout = GridLayout(
      Sheet(
        name: 's',
        rows: {
          199: {19: const Cell.text('end')},
        },
        merges: [CellRange.parse('B2:C3')],
        frozenRows: 1,
        frozenColumns: 1,
      ),
    );
    const view = Size(360, 560);
    final offset = layout.offsetFor(const CellRef(100, 5), view);
    Offset at(double x, double y) =>
        Offset(layout.rowHeaderWidth + x, columnHeaderHeight + y);
    expect(layout.cellAt(at(1, 1), offset, view), const CellRef(0, 0));
    expect(layout.topLeft(offset, view), const CellRef(100, 5));
    expect(
      layout.cellAt(at(layout.columnStarts[2] + 1, 50), Offset.zero, view),
      const CellRef(1, 1),
    );
    expect(layout.cellAt(const Offset(1, 1), offset, view), isNull);
  });

  test('PDF pages cover every column of a wide sheet', () {
    final layout = GridLayout(
      Sheet(
        name: 's',
        rows: {
          0: {for (var c = 0; c < 40; c++) c: Cell.text('c$c')},
        },
      ),
    );
    final pages =
        layoutPdf(layout, DateSystem.excel1900)['pages']!
            as List<List<Object?>>;
    expect(pages.length, greaterThan(1));
    expect(pages.fold<int>(0, (n, p) => n + p.length), 40);
  });
}
