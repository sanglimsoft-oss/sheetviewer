import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import 'grid_layout.dart';

const double minZoom = 0.5;
const double maxZoom = 3;

/// Scroll position and zoom of a [SheetGrid].
class GridController extends ChangeNotifier {
  GridController({CellRef initial = const CellRef(0, 0)})
    : topLeft = initial,
      _pending = initial;

  Offset offset = Offset.zero;
  double zoom = 1;

  /// The first visible cell, for restoring the position later.
  CellRef topLeft;

  CellRef? _pending;
  CellRef? _reveal;

  /// Starts over at [ref], for another sheet.
  void jumpTo(CellRef ref) {
    _pending = ref;
    _reveal = null;
    topLeft = ref;
    notifyListeners();
  }

  /// Scrolls until [ref] is visible.
  void reveal(CellRef ref) {
    _reveal = ref;
    notifyListeners();
  }

  void resetZoom() {
    zoom = 1;
    notifyListeners();
  }

  void _moveTo(Offset value, double scale) {
    offset = value;
    zoom = scale;
    notifyListeners();
  }
}

/// A zoomable table that paints only the visible cells.
class SheetGrid extends StatefulWidget {
  const SheetGrid({
    super.key,
    required this.layout,
    required this.controller,
    required this.dateSystem,
    required this.onTapCell,
    this.selected,
  });

  final GridLayout layout;
  final GridController controller;
  final DateSystem dateSystem;
  final CellRef? selected;
  final ValueChanged<CellRef> onTapCell;

  @override
  State<SheetGrid> createState() => _SheetGridState();
}

class _SheetGridState extends State<SheetGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fling = AnimationController.unbounded(
    vsync: this,
  )..addListener(_onFling);
  Offset _flingStart = Offset.zero;
  Offset _flingDirection = Offset.zero;
  double _startZoom = 1;
  final _texts = CellTextCache();
  Size _size = Size.zero;

  GridController get _controller => widget.controller;
  Size get _view => _size / _controller.zoom;

  @override
  void dispose() {
    _fling.dispose();
    _texts.dispose();
    super.dispose();
  }

  void _move(Offset offset, [double? zoom]) {
    final scale = zoom ?? _controller.zoom;
    _controller._moveTo(
      widget.layout.clampOffset(offset, _size / scale),
      scale,
    );
    _controller.topLeft = widget.layout.topLeft(_controller.offset, _view);
  }

  void _onFling() => _move(_flingStart + _flingDirection * _fling.value);

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final old = _controller.zoom;
    final zoom = (_startZoom * details.scale).clamp(minZoom, maxZoom);
    // Keep the content under the fingers in place while zooming.
    final body =
        details.localFocalPoint -
        Offset(widget.layout.rowHeaderWidth, columnHeaderHeight) * zoom;
    _move(
      _controller.offset +
          body / old -
          body / zoom -
          details.focalPointDelta / zoom,
      zoom,
    );
  }

  void _onScaleEnd(ScaleEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond / _controller.zoom;
    if (velocity.distance < 100 || details.pointerCount > 0) return;
    _flingStart = _controller.offset;
    _flingDirection = -velocity / velocity.distance;
    _fling.animateWith(FrictionSimulation(0.135, 0, velocity.distance));
  }

  void _applyRequests() {
    final pending = _controller._pending;
    final reveal = _controller._reveal;
    if (pending != null) {
      _controller._pending = null;
      _controller.offset = widget.layout.offsetFor(pending, _view);
    }
    if (reveal != null) {
      _controller._reveal = null;
      _controller.offset = widget.layout.reveal(
        reveal,
        _controller.offset,
        _view,
      );
    }
    _controller.offset = widget.layout.clampOffset(_controller.offset, _view);
    _controller.topLeft = widget.layout.topLeft(_controller.offset, _view);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Listener(
          onPointerDown: (_) => _fling.stop(),
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              _move(_controller.offset + event.scrollDelta / _controller.zoom);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => _startZoom = _controller.zoom,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            onTapUp: (details) {
              final ref = widget.layout.cellAt(
                details.localPosition / _controller.zoom,
                _controller.offset,
                _view,
              );
              if (ref != null) widget.onTapCell(ref);
            },
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                _applyRequests();
                return CustomPaint(
                  size: _size,
                  painter: GridPainter(
                    layout: widget.layout,
                    offset: _controller.offset,
                    zoom: _controller.zoom,
                    dateSystem: widget.dateSystem,
                    texts: _texts,
                    selected: widget.selected,
                    colors: Theme.of(context).colorScheme,
                    fontFamily: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.fontFamily,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

typedef _Span = ({int first, int last});

typedef _TextKey = ({
  String text,
  double width,
  int maxLines,
  Color color,
  bool bold,
  bool italic,
  TextAlign align,
  String? fontFamily,
  bool number,
});

/// Keeps laid out cell texts, so that scrolling does not lay them out again.
///
/// Entries are keyed by everything that changes the layout, so they never
/// go stale when the sheet or the theme changes.
class CellTextCache {
  CellTextCache({this.capacity = 4000}) {
    PaintingBinding.instance.systemFonts.addListener(clear);
  }

  final int capacity;
  final _painters = <_TextKey, TextPainter>{};

  int get length => _painters.length;

  TextPainter _get(_TextKey key, TextPainter Function() create) {
    var painter = _painters.remove(key);
    if (painter == null) {
      painter = create();
      if (_painters.length >= capacity) {
        _painters.remove(_painters.keys.first)!.dispose();
      }
    }
    return _painters[key] = painter;
  }

  void clear() {
    for (final painter in _painters.values) {
      painter.dispose();
    }
    _painters.clear();
  }

  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(clear);
    clear();
  }
}

class GridPainter extends CustomPainter {
  GridPainter({
    required this.layout,
    required this.offset,
    required this.zoom,
    required this.dateSystem,
    required this.colors,
    required this.texts,
    this.fontFamily,
    this.selected,
  });

  final GridLayout layout;
  final Offset offset;
  final double zoom;
  final DateSystem dateSystem;
  final ColorScheme colors;
  final CellTextCache texts;

  /// The app's font, so that cells read like the rest of the screen.
  final String? fontFamily;
  final CellRef? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final view = size / zoom;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(zoom)
      ..drawRect(Offset.zero & view, Paint()..color = colors.surface);
    final left = layout.rowHeaderWidth;
    const top = columnHeaderHeight;
    final rows = layout.pinnedRows(view);
    final columns = layout.pinnedColumns(view);
    final splitX = left + layout.columnStarts[columns];
    final splitY = top + layout.rowStarts[rows];
    for (final frozenRow in [false, true]) {
      for (final frozenColumn in [false, true]) {
        if ((frozenRow && rows == 0) || (frozenColumn && columns == 0)) {
          continue;
        }
        final clip = Rect.fromLTRB(
          frozenColumn ? left : splitX,
          frozenRow ? top : splitY,
          frozenColumn ? splitX : view.width,
          frozenRow ? splitY : view.height,
        );
        if (clip.width <= 0 || clip.height <= 0) continue;
        final origin = Offset(
          left - (frozenColumn ? 0 : offset.dx),
          top - (frozenRow ? 0 : offset.dy),
        );
        _paintCells(canvas, clip, origin);
      }
    }
    _paintHeaders(canvas, view, rows, columns);
    final line = Paint()
      ..color = colors.outline
      ..strokeWidth = 1.5;
    if (rows > 0) {
      canvas.drawLine(Offset(0, splitY), Offset(view.width, splitY), line);
    }
    if (columns > 0) {
      canvas.drawLine(Offset(splitX, 0), Offset(splitX, view.height), line);
    }
    canvas.restore();
  }

  _Span _span(Float64List starts, double from, double to) => (
    first: GridLayout.indexAt(starts, from),
    last: GridLayout.indexAt(starts, to),
  );

  Rect _rect(CellRange range, Offset origin) => Rect.fromLTRB(
    layout.columnStarts[range.start.column],
    layout.rowStarts[range.start.row],
    layout.columnStarts[range.end.column + 1],
    layout.rowStarts[range.end.row + 1],
  ).shift(origin);

  void _paintCells(Canvas canvas, Rect clip, Offset origin) {
    canvas
      ..save()
      ..clipRect(clip);
    final rows = _span(
      layout.rowStarts,
      clip.top - origin.dy,
      clip.bottom - origin.dy,
    );
    final columns = _span(
      layout.columnStarts,
      clip.left - origin.dx,
      clip.right - origin.dx,
    );
    final merges = [
      for (final m in layout.sheet.merges)
        if (m.start.row <= rows.last &&
            m.end.row >= rows.first &&
            m.start.column <= columns.last &&
            m.end.column >= columns.first)
          m,
    ];
    final grid = Paint()
      ..color = colors.outlineVariant
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    for (var r = rows.first; r <= rows.last; r++) {
      for (var c = columns.first; c <= columns.last; c++) {
        final ref = CellRef(r, c);
        if (merges.any((m) => m.contains(ref))) continue;
        final rect = _rect(CellRange(ref, ref), origin);
        if (rect.width <= 0 || rect.height <= 0) continue;
        _paintCell(canvas, rect, layout.sheet.cell(r, c), grid);
      }
    }
    for (final merge in merges) {
      _paintCell(
        canvas,
        _rect(merge, origin),
        layout.sheet.cell(merge.start.row, merge.start.column),
        grid,
      );
    }
    final ref = selected;
    if (ref != null && ref.row < layout.rowCount) {
      if (ref.column < layout.columnCount) {
        final range = layout.mergeAt(ref) ?? CellRange(ref, ref);
        canvas.drawRect(
          _rect(range, origin).deflate(1),
          Paint()
            ..color = colors.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    canvas.restore();
  }

  void _paintCell(Canvas canvas, Rect rect, Cell? cell, Paint grid) {
    final style = cell?.style;
    final fill = style?.fillColor;
    if (fill != null) canvas.drawRect(rect, Paint()..color = Color(fill));
    canvas.drawRect(rect, grid);
    if (cell == null || style == null) return;
    final text = cell.displayText(dateSystem);
    if (text.isEmpty) return;
    final background = fill == null ? colors.surface : Color(fill);
    final fallback = background.computeLuminance() > 0.4
        ? Colors.black87
        : Colors.white;
    var color = style.textColor == null ? fallback : Color(style.textColor!);
    // A file color that disappears on a dark or light background.
    final a = color.computeLuminance() + 0.05;
    final b = background.computeLuminance() + 0.05;
    if (fill == null && (a > b ? a / b : b / a) < 2) color = fallback;
    final align = switch (style.horizontal) {
      HorizontalAlignment.left => TextAlign.left,
      HorizontalAlignment.right => TextAlign.right,
      HorizontalAlignment.center => TextAlign.center,
      _ => switch (cell.type) {
        CellType.number => TextAlign.right,
        CellType.boolean || CellType.error => TextAlign.center,
        _ => TextAlign.left,
      },
    };
    final width = rect.width - 8;
    if (width <= 0) return;
    final multiline = style.wrap;
    final number = cell.type == CellType.number;
    final maxLines = multiline
        ? ((rect.height - 4) / 16).floor().clamp(1, 20)
        : 1;
    final painter = texts._get(
      (
        text: text,
        width: width,
        maxLines: maxLines,
        color: color,
        bold: style.bold,
        italic: style.italic,
        align: align,
        fontFamily: fontFamily,
        number: number,
      ),
      () {
        TextPainter build(String value) => TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              color: color,
              fontFamily: fontFamily,
              fontSize: 13,
              height: 1.25,
              fontWeight: style.bold ? FontWeight.w700 : FontWeight.w400,
              fontStyle: style.italic ? FontStyle.italic : FontStyle.normal,
            ),
          ),
          textAlign: align,
          textDirection: TextDirection.ltr,
          maxLines: maxLines,
          ellipsis: '…',
        );
        var painter = build(multiline ? text : text.replaceAll('\n', ' '));
        painter.layout(minWidth: width, maxWidth: width);
        // A cut off number would read as another number.
        if (number && painter.didExceedMaxLines) {
          painter.dispose();
          painter = build('###')..layout(minWidth: width, maxWidth: width);
        }
        return painter;
      },
    );
    final dy = switch (style.vertical) {
      VerticalAlignment.top => 2.0,
      VerticalAlignment.center => (rect.height - painter.height) / 2,
      VerticalAlignment.bottom => rect.height - painter.height - 2,
    };
    canvas
      ..save()
      ..clipRect(rect);
    painter.paint(canvas, Offset(rect.left + 4, rect.top + dy));
    canvas.restore();
  }

  void _paintHeaders(Canvas canvas, Size view, int rows, int columns) {
    final left = layout.rowHeaderWidth;
    const top = columnHeaderHeight;
    final back = Paint()..color = colors.surfaceContainerHigh;
    final border = Paint()
      ..color = colors.outlineVariant
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    void label(String text, Rect rect) {
      if (rect.width <= 0 || rect.height <= 0) return;
      canvas.drawRect(rect, border);
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontFamily: fontFamily,
            fontSize: 11,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (painter.width <= rect.width && painter.height <= rect.height) {
        painter.paint(
          canvas,
          rect.center - Offset(painter.width / 2, painter.height / 2),
        );
      }
      painter.dispose();
    }

    void strip({required bool horizontal, required int pinned}) {
      final starts = horizontal ? layout.columnStarts : layout.rowStarts;
      final head = horizontal ? left : top;
      final extent = horizontal ? view.width : view.height;
      final scroll = horizontal ? offset.dx : offset.dy;
      final area = horizontal
          ? Rect.fromLTRB(left, 0, view.width, top)
          : Rect.fromLTRB(0, top, left, view.height);
      canvas.drawRect(area, back);
      for (final frozen in [false, true]) {
        final from = head + (frozen ? 0 : starts[pinned]);
        final to = frozen ? head + starts[pinned] : extent;
        if (to <= from) continue;
        final origin = head - (frozen ? 0 : scroll);
        final span = _span(starts, from - origin, to - origin);
        canvas
          ..save()
          ..clipRect(
            horizontal
                ? Rect.fromLTRB(from, 0, to, top)
                : Rect.fromLTRB(0, from, left, to),
          );
        for (var i = span.first; i <= span.last; i++) {
          final a = origin + starts[i];
          final b = origin + starts[i + 1];
          label(
            horizontal ? columnName(i) : '${i + 1}',
            horizontal
                ? Rect.fromLTRB(a, 0, b, top)
                : Rect.fromLTRB(0, a, left, b),
          );
        }
        canvas.restore();
      }
    }

    strip(horizontal: true, pinned: columns);
    strip(horizontal: false, pinned: rows);
    canvas.drawRect(Rect.fromLTWH(0, 0, left, top), back);
  }

  /// Lets screen readers read the cells near the top left.
  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final view = size / zoom;
    final first = layout.topLeft(offset, view);
    return [
      for (var r = first.row; r < layout.rowCount && r < first.row + 20; r++)
        for (
          var c = first.column;
          c < layout.columnCount && c < first.column + 6;
          c++
        )
          if (layout.sheet.cell(r, c) case final Cell cell
              when cell.type != CellType.empty)
            CustomPainterSemantics(
              rect:
                  Rect.fromLTRB(
                        layout.columnStarts[c] - offset.dx,
                        layout.rowStarts[r] - offset.dy,
                        layout.columnStarts[c + 1] - offset.dx,
                        layout.rowStarts[r + 1] - offset.dy,
                      )
                      .shift(Offset(layout.rowHeaderWidth, columnHeaderHeight))
                      .scaled(zoom),
              properties: SemanticsProperties(
                label: '${CellRef(r, c)} ${cell.displayText(dateSystem)}',
                textDirection: TextDirection.ltr,
              ),
            ),
    ];
  };

  @override
  bool shouldRepaint(GridPainter old) =>
      old.layout != layout ||
      old.offset != offset ||
      old.zoom != zoom ||
      old.selected != selected ||
      old.colors != colors ||
      old.fontFamily != fontFamily;
}

extension on Rect {
  Rect scaled(double factor) => Rect.fromLTRB(
    left * factor,
    top * factor,
    right * factor,
    bottom * factor,
  );
}
