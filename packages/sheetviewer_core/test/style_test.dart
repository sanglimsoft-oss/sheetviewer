import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('reads fonts, fills, alignment and theme tint', () {
    final sheet = XlsxWorkbook.open(
      xlsxOf(
        {'S': '<sheetData><row><c s="1"/><c s="0"/></row></sheetData>'},
        styles: '<numFmts><numFmt numFmtId="164" formatCode="0.0"/></numFmts>'
            '<fonts><font/><font><b/><i val="1"/><color rgb="00FF0000"/></font>'
            '</fonts>'
            '<fills><fill><patternFill patternType="none"/></fill>'
            '<fill><patternFill patternType="solid">'
            '<fgColor theme="4" tint="0.5"/></patternFill></fill></fills>'
            '<cellXfs><xf/><xf numFmtId="164" fontId="1" fillId="1">'
            '<alignment horizontal="center" vertical="top" wrapText="1"/>'
            '</xf></cellXfs>',
        theme: '<a:theme xmlns:a="a"><a:clrScheme>'
            '<a:accent1><a:srgbClr val="000000"/></a:accent1>'
            '</a:clrScheme></a:theme>',
      ),
    ).sheet(0);
    final style = sheet.cell(0, 0)!.style;
    expect(style.bold, isTrue);
    expect(style.italic, isTrue);
    expect(style.wrap, isTrue);
    expect(style.textColor, 0xffff0000);
    // Black lightened halfway: 255 * 0.5 rounds to 128.
    expect(style.fillColor, 0xff808080);
    expect(style.horizontal, HorizontalAlignment.center);
    expect(style.vertical, VerticalAlignment.top);
    expect(style.numberFormat, '0.0');
    expect(sheet.cell(0, 1), isNull);
  });

  test('tints by lightness', () {
    expect(applyTint(0xffffffff, -0.5), 0xff808080);
    expect(applyTint(0xffff0000, 0.5), 0xffff8080);
    expect(applyTint(0xff123456, 0), 0xff123456);
  });
}
