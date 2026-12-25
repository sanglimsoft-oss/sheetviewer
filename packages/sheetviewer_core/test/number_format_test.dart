import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

void main() {
  void check(num value, String format, String expected) => expect(
        formatNumber(value, format),
        expected,
        reason: '$value with $format',
      );

  test('General', () {
    check(0, 'General', '0');
    check(42, 'General', '42');
    check(-2.5, 'General', '-2.5');
    check(0.1 + 0.2, 'General', '0.3');
    check(123456789012, 'General', '1.23457E+11');
    check(-4, '"n "General', '-n 4');
  });

  test('digits, grouping, percent and scaling', () {
    check(1234567.891, '#,##0.00', '1,234,567.89');
    check(1.005, '0.00', '1.01');
    check(5, '000', '005');
    check(0.5, '#.##', '.5');
    check(0.256, '0%', '26%');
    check(0.1234, '0.00%', '12.34%');
    check(1234567, '#,##0,', '1,235');
    check(5551234, '000-0000', '555-1234');
    check(-0.001, '0.00', '0.00');
    check(12345, '0.00E+00', '1.23E+04');
    check(99999, '0.00E+00', '1.00E+05');
    check(0.0099999, '0.00E+00', '1.00E-02');
    check(999960, '##0.0E+0', '1.0E+6');
    check(12345, '##0.0E+0', '12.3E+3');
  });

  test('sections, currency and literals', () {
    const accounting = r'$#,##0_);[Red]($#,##0)';
    check(1500, accounting, r'$1,500 ');
    check(-1500, accounting, r'($1,500)');
    check(0, '0;-0;"zero"', 'zero');
    check(-3, '0.0', '-3.0');
    check(1000, r'[$€-407] #,##0', '€ 1,000');
    check(1000, '"KRW "#,##0', 'KRW 1,000');
    check(7, '# ?/?', '7');
    check(5, '@', '5');
  });

  test('text section', () {
    expect(formatText('a', '@'), 'a');
    expect(formatText('a', '"<"@">"'), '<a>');
    expect(formatText('a', '0;0;0;"t:"@'), 't:a');
    expect(formatText('a', '0.00'), 'a');
  });

  test('built-in ids', () {
    expect(builtInNumberFormat(4), '#,##0.00');
    expect(builtInNumberFormat(30), 'yyyy-mm-dd');
    expect(builtInNumberFormat(999), 'General');
  });
}
