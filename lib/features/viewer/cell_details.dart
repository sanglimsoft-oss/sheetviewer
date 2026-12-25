import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../core/tr.dart';

/// Shows the whole content of a cell with a copy button.
Future<void> showCellDetails(
  BuildContext context, {
  required CellRef ref,
  required Cell? cell,
  required DateSystem dateSystem,
}) {
  final text = cell?.displayText(dateSystem) ?? '';
  final raw = cell?.value is num ? '${cell!.value}' : null;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      Widget section(String title, String value) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            SelectableText(value),
          ],
        ),
      );
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('$ref', style: Theme.of(context).textTheme.titleLarge),
              section(
                tr(context, 'Content', '내용'),
                text.isEmpty ? tr(context, '(empty)', '(비어 있음)') : text,
              ),
              if (raw != null && raw != text)
                section(tr(context, 'Stored value', '저장된 값'), raw),
              if (cell?.formula case final formula?)
                section(
                  tr(context, 'Formula (not recalculated)', '수식 (다시 계산하지 않음)'),
                  '=$formula',
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: Text(tr(context, 'Copy', '복사')),
                onPressed: text.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) Navigator.of(context).pop();
                      },
              ),
            ],
          ),
        ),
      );
    },
  );
}
