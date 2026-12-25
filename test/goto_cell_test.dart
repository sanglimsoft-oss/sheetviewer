import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheetviewer/features/viewer/goto_cell.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

void main() {
  testWidgets('accepts a cell inside the sheet only', (tester) async {
    CellRef? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await askCellRef(context, rows: 10, columns: 3),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    Future<void> enter(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }

    await enter('hello');
    expect(find.byType(AlertDialog), findsOneWidget);
    await enter('D1');
    expect(find.textContaining('C10'), findsOneWidget);
    await enter('b7');
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, const CellRef(6, 1));
  });
}
