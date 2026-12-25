import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import 'errors.dart';
import 'text_decoding.dart';
import 'zip.dart';

const _badXml = SheetException(SheetError.corrupt, 'Damaged XML part');

/// Name without its namespace prefix.
String localName(String name) => name.substring(name.indexOf(':') + 1);

/// Attribute lookup by local name.
String? attribute(XmlStartElementEvent element, String name) {
  for (final a in element.attributes) {
    if (a.name == name) return a.value;
  }
  return null;
}

/// Streams the events of a part; a missing part is empty.
Iterable<XmlEvent> partEvents(ZipReader zip, String path) sync* {
  final bytes = zip.read(path);
  if (bytes == null) return;
  try {
    // An explicit loop, so parse errors surface inside this try block.
    for (final event in parseEvents(
      decodeText(bytes),
      validateNesting: true,
    )) {
      yield event;
    }
  } on XmlException {
    throw _badXml;
  }
}

/// Parses a small part into a tree; returns null if it is missing.
XmlElement? partDocument(ZipReader zip, String path) {
  final bytes = zip.read(path);
  if (bytes == null) return null;
  try {
    return XmlDocument.parse(decodeText(bytes)).rootElement;
  } on XmlException {
    throw _badXml;
  } on StateError {
    throw _badXml;
  }
}

/// Descendant elements with the given local name.
Iterable<XmlElement> elements(XmlElement? parent, String name) => parent == null
    ? const []
    : parent.descendantElements.where((e) => e.name.local == name);

/// First descendant with the given local name.
XmlElement? firstElement(XmlElement? parent, String name) =>
    elements(parent, name).firstOrNull;
