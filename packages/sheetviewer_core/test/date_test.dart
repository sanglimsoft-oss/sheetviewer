import 'package:sheetviewer_core/sheetviewer_core.dart';
import 'package:test/test.dart';

void main() {
  test('1900 system keeps the leap year bug', () {
    expect(formatNumber(1, 'yyyy-mm-dd'), '1900-01-01');
    expect(formatNumber(59, 'yyyy-mm-dd'), '1900-02-28');
    expect(formatNumber(60, 'yyyy-mm-dd'), '1900-02-29');
    expect(formatNumber(61, 'yyyy-mm-dd'), '1900-03-01');
    expect(formatNumber(45292, 'yyyy-mm-dd'), '2024-01-01');
    expect(formatNumber(45292, 'ddd, mmm d, yyyy'), 'Mon, Jan 1, 2024');
  });

  test('1904 system', () {
    String format(num v) =>
        formatNumber(v, 'yyyy-mm-dd', dateSystem: DateSystem.excel1904);
    expect(format(0), '1904-01-01');
    expect(format(43830), '2024-01-01');
  });

  test('times, minutes and elapsed hours', () {
    // 48645 seconds is 13:30:45.
    const t = 48645 / 86400;
    expect(formatNumber(t, 'h:mm'), '13:30');
    expect(formatNumber(t, 'h:mm:ss AM/PM'), '1:30:45 PM');
    expect(formatNumber(t, 'mm:ss'), '30:45');
    expect(formatNumber(1.5, '[h]:mm'), '36:00');
    expect(formatNumber(1.5 / 86400, 'mm:ss.0'), '00:01.5');
    expect(formatNumber(0.99999999, 'yyyy-mm-dd hh:mm'), '1900-01-01 00:00');
  });

  test('out of range', () {
    expect(formatNumber(-1, 'yyyy'), '########');
    expect(serialToDate(-1), isNull);
    expect(serialToDate(2958466), isNull);
    expect(serialToDate(2958465)!.year, 9999);
  });
}
