import 'package:xml/xml_events.dart';

import 'xlsx_xml.dart';

/// Joins the runs of rich text, skipping phonetic guides.
class RichTextCollector {
  final _text = StringBuffer();
  var _inText = false;
  var _phonetic = 0;

  /// Feeds one event from inside a string item.
  void add(XmlEvent event) {
    if (event is XmlStartElementEvent) {
      final name = localName(event.name);
      if (name == 't') _inText = !event.isSelfClosing;
      if (name == 'rPh' && !event.isSelfClosing) _phonetic++;
    } else if (event is XmlEndElementEvent) {
      final name = localName(event.name);
      if (name == 't') _inText = false;
      if (name == 'rPh') _phonetic--;
    } else if (_inText && _phonetic == 0) {
      if (event is XmlTextEvent) _text.write(event.value);
      if (event is XmlCDATAEvent) _text.write(event.value);
    }
  }

  /// Returns the collected text and resets the collector.
  String take() {
    final result = _text.toString().replaceAllMapped(
          _escape,
          (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)),
        );
    _text.clear();
    return result;
  }

  // OOXML writes characters XML cannot hold as _x000D_.
  static final _escape = RegExp('_x([0-9A-Fa-f]{4})_');
}

/// Reads the shared string table.
List<String> readSharedStrings(Iterable<XmlEvent> events) {
  final result = <String>[];
  final text = RichTextCollector();
  var inside = false;
  for (final event in events) {
    if (event is XmlStartElementEvent && localName(event.name) == 'si') {
      if (event.isSelfClosing) {
        result.add('');
      } else {
        inside = true;
      }
    } else if (event is XmlEndElementEvent && localName(event.name) == 'si') {
      inside = false;
      result.add(text.take());
    } else if (inside) {
      text.add(event);
    }
  }
  return result;
}
