import 'package:flutter/material.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../core/tr.dart';

/// Asks for an A1 reference inside a sheet of [rows] by [columns].
Future<CellRef?> askCellRef(
  BuildContext context, {
  required int rows,
  required int columns,
}) => showDialog<CellRef>(
  context: context,
  builder: (context) => _GotoDialog(rows: rows, columns: columns),
);

class _GotoDialog extends StatefulWidget {
  const _GotoDialog({required this.rows, required this.columns});

  final int rows;
  final int columns;

  @override
  State<_GotoDialog> createState() => _GotoDialogState();
}

class _GotoDialogState extends State<_GotoDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final CellRef ref;
    try {
      ref = CellRef.parse(_text.text.trim());
    } on FormatException {
      return setState(
        () => _error = tr(context, 'Enter a cell like B12', 'B12처럼 입력하세요'),
      );
    }
    if (ref.row >= widget.rows || ref.column >= widget.columns) {
      final last = CellRef(widget.rows - 1, widget.columns - 1);
      return setState(
        () => _error = tr(context, 'The last cell is $last', '마지막 셀은 $last입니다'),
      );
    }
    Navigator.pop(context, ref);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'Go to cell', '셀로 이동')),
    content: TextField(
      controller: _text,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.go,
      decoration: InputDecoration(hintText: 'A1', errorText: _error),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel', '취소')),
      ),
      FilledButton(onPressed: _submit, child: Text(tr(context, 'Go', '이동'))),
    ],
  );
}
