/// The epoch a workbook counts its date serials from.
enum DateSystem {
  /// Serial 1 is 1900-01-01, including the non-existent 1900-02-29.
  excel1900,

  /// Serial 0 is 1904-01-01.
  excel1904,
}

/// Calendar fields of a date serial.
///
/// Not a [DateTime], because the 1900 system contains 1900-02-29.
typedef SerialDate = ({
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
  int millisecond,
  int weekday,
});

/// Converts a serial (days, fraction is time of day) to calendar fields.
///
/// The time is rounded to the nearest [precisionMillis]. Returns null outside
/// the range a spreadsheet can display. `weekday` is 0 for Sunday.
SerialDate? serialToDate(
  num serial, {
  DateSystem system = DateSystem.excel1900,
  int precisionMillis = 1,
}) {
  if (!serial.isFinite || serial < 0 || serial >= 2958466) return null;
  final total = (serial * 86400000 / precisionMillis).round() * precisionMillis;
  final days = total ~/ 86400000;
  final millis = total % 86400000;
  final int weekday;
  int year, month, day;
  if (system == DateSystem.excel1900) {
    // Excel's weekdays follow its own fictional leap day, so they are derived
    // from the serial rather than from the real calendar.
    weekday = (days + 6) % 7;
    if (days == 0) {
      (year, month, day) = (1900, 1, 0);
    } else if (days == 60) {
      (year, month, day) = (1900, 2, 29);
    } else {
      final date = DateTime.utc(1899, 12, days < 60 ? 31 + days : 30 + days);
      (year, month, day) = (date.year, date.month, date.day);
    }
  } else {
    final date = DateTime.utc(1904, 1, 1 + days);
    (year, month, day) = (date.year, date.month, date.day);
    weekday = date.weekday % 7;
  }
  if (year > 9999) return null;
  return (
    year: year,
    month: month,
    day: day,
    hour: millis ~/ 3600000,
    minute: millis ~/ 60000 % 60,
    second: millis ~/ 1000 % 60,
    millisecond: millis % 1000,
    weekday: weekday,
  );
}
