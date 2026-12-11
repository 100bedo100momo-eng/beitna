/// All calendar arithmetic in the app happens in the household's time zone:
/// `Africa/Cairo` (Egypt, UTC+2 in winter, UTC+3 while daylight saving is
/// active).
///
/// Storing a plain `DateTime` is not enough: `DateTime.local()` depends on the
/// device zone, and a household that travels would silently move its month
/// boundaries. Every boundary is therefore computed from the UTC instant with
/// an explicit offset table.
library;

const String billingTimeZone = 'Africa/Cairo';

const int winterOffsetMinutes = 120;
const int summerOffsetMinutes = 180;

/// Cairo's daylight saving rules.
///
/// * From 2023: DST starts on the last Friday of April at 00:00 local and
///   ends on the last Thursday of October at 23:00 local (Egypt re-introduced
///   DST in 2023 after a decade without it).
/// * 2015-2022: DST started on the last Friday of April at 00:00 and ended on
///   the last Friday of October at 24:00.
/// * Before 2015: no DST (UTC+2 all year).

/// Returns the UTC instant when DST starts in [year], or `null`.
int? _dstStartUtcMs(int year) {
  if (year < 2015) return null;
  final localStart = _localMsAtMidnight(year, 4, _lastWeekdayOfMonth(year, 4, 5));
  return localStart - winterOffsetMinutes * 60000;
}

/// Returns the UTC instant when DST ends in [year], or `null`.
int? _dstEndUtcMs(int year) {
  if (year < 2015) return null;
  if (year >= 2023) {
    // Last Thursday of October, 23:00 local (still summer time).
    final localEnd = _localMsAt(year, 10, _lastWeekdayOfMonth(year, 10, 4), 23);
    return localEnd - summerOffsetMinutes * 60000;
  }
  // Last Friday of October at 24:00 local.
  final localEnd = _localMsAtMidnight(year, 10, _lastWeekdayOfMonth(year, 10, 5)) +
      24 * 3600 * 1000;
  return localEnd - summerOffsetMinutes * 60000;
}

int _localMsAtMidnight(int year, int month, int day) => _localMsAt(year, month, day, 0);

int _localMsAt(int year, int month, int day, int hour) {
  return DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;
}

/// Last [weekday] (1 = Monday … 7 = Sunday) of [month].
int _lastWeekdayOfMonth(int year, int month, int weekday) {
  final days = daysInMonth(year, month);
  for (var day = days; day >= 1; day--) {
    if (_weekdayOf(year, month, day) == weekday) return day;
  }
  throw StateError('No $weekday in $month');
}

int _weekdayOf(int year, int month, int day) => DateTime.utc(year, month, day).weekday;

/// Offset from UTC, in minutes, at [utcMs].
int offsetMinutesAt(int utcMs) {
  var offset = winterOffsetMinutes;
  // The offset can only change at a transition; two passes are enough because
  // the transitions themselves are computed from the previous offset.
  for (var i = 0; i < 4; i++) {
    final year = _cairoYear(utcMs, offset);
    final start = _dstStartUtcMs(year) ?? _dstStartUtcMs(year - 1);
    final end = _dstEndUtcMs(year) ?? _dstEndUtcMs(year + 1);
    final inDst = (start != null && end != null) && utcMs >= start && utcMs < end;
    final next = inDst ? summerOffsetMinutes : winterOffsetMinutes;
    if (next == offset) break;
    offset = next;
  }
  return offset;
}

/// `true` when [utcMs] falls inside daylight saving time.
bool isDaylightSaving(int utcMs) => offsetMinutesAt(utcMs) == summerOffsetMinutes;

/// Converts a UTC instant into Cairo wall-clock parts.
DateTime cairoDateTime(int utcMs) =>
    DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).add(Duration(minutes: offsetMinutesAt(utcMs)));

/// Converts Cairo wall-clock parts (`1970-01-01 00:00` semantics, no zone) into
/// a UTC instant.
int cairoToUtcMs(int year, int month, int day, [int hour = 0, int minute = 0]) {
  var guess = DateTime.utc(year, month, day, hour, minute).millisecondsSinceEpoch;
  for (var i = 0; i < 4; i++) {
    final candidate = DateTime.utc(year, month, day, hour, minute)
        .millisecondsSinceEpoch -
        offsetMinutesAt(guess) * 60000;
    if (candidate == guess) break;
    guess = candidate;
  }
  return guess;
}

/// Calendar year of the Cairo wall clock for [utcMs] under [offsetMinutes].
/// Takes the offset explicitly: calling [cairoDateTime] here would recurse.
int _cairoYear(int utcMs, int offsetMinutes) =>
    DateTime.fromMillisecondsSinceEpoch(utcMs + offsetMinutes * 60000, isUtc: true).year;

/// `true` when [utcMs] is inside [window].
bool isWithinWindow(MonthWindow window, int utcMs) =>
    utcMs >= window.startUtcMs && utcMs < window.endUtcMs;

/// Inclusive/exclusive bounds of a calendar month in Cairo time.
class MonthWindow {
  const MonthWindow({
    required this.year,
    required this.month,
    required this.startUtcMs,
    required this.endUtcMs,
  });

  final int year;
  final int month;
  final int startUtcMs;
  final int endUtcMs;

  int get days => (endUtcMs - startUtcMs) ~/ 86400000;

  /// `YYYY-MM` — the key used by bills, reports and checksums.
  String get key {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  bool contains(DateTime date) => isWithinWindow(this, date.millisecondsSinceEpoch);

  MonthWindow get previous => _windowForShift(-1);

  MonthWindow get next => _windowForShift(1);

  MonthWindow get previousYear {
    final (year, month) = _shiftMonth(this.year, this.month, -12);
    final (nextYear, nextMonth) = _shiftMonth(this.year, this.month, -11);
    return MonthWindow(
      year: year,
      month: month,
      startUtcMs: cairoToUtcMs(year, month, 1),
      endUtcMs: cairoToUtcMs(nextYear, nextMonth, 1),
    );
  }

  MonthWindow _windowForShift(int delta) {
    final (year, month) = _shiftMonth(this.year, this.month, delta);
    final (nextYear, nextMonth) = _shiftMonth(this.year, this.month, delta + 1);
    return MonthWindow(
      year: year,
      month: month,
      startUtcMs: cairoToUtcMs(year, month, 1),
      endUtcMs: cairoToUtcMs(nextYear, nextMonth, 1),
    );
  }
}

(int, int) _shiftMonth(int year, int month, int delta) {
  final total = (year * 12 + (month - 1)) + delta;
  return (total ~/ 12, (total % 12) + 1);
}

/// Month window containing [utcMs].
MonthWindow monthWindowFor(int utcMs) {
  final local = cairoDateTime(utcMs);
  final (nextYear, nextMonth) = _shiftMonth(local.year, local.month, 1);
  return MonthWindow(
    year: local.year,
    month: local.month,
    startUtcMs: cairoToUtcMs(local.year, local.month, 1),
    endUtcMs: cairoToUtcMs(nextYear, nextMonth, 1),
  );
}

/// Number of days in [month] of [year] (Gregorian).
int daysInMonth(int year, int month) {
  if (month == 2) {
    final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    return leap ? 29 : 28;
  }
  const lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return lengths[month - 1];
}

/// Returns the day of [month] to use for a due day: `31` becomes the last day
/// of February, and so on. `31` in a 31-day month stays `31`.
int clampDayToMonth(int year, int month, int day) {
  final max = daysInMonth(year, month);
  if (day <= 0) return 1;
  if (day > max) return max;
  return day;
}

/// Day of month to use for a recurring bill due on [day] of [year]/[month].
int dueDayFor(int year, int month, int configuredDay) =>
    clampDayToMonth(year, month, configuredDay);

/// `true` when [year]/[month] is before the month currently being billed.
bool isBeforeMonth(int year, int month, int currentYear, int currentMonth) {
  if (year != currentYear) return year < currentYear;
  return month < currentMonth;
}

/// `true` when [year]/[month] is the current Cairo month.
bool isCurrentMonth(int year, int month) {
  final now = cairoDateTime(DateTime.now().millisecondsSinceEpoch);
  return year == now.year && month == now.month;
}

/// Format helpers used by receipts and reports.
String formatCairoDate(int utcMs, {bool useArabicDigits = false}) {
  final d = cairoDateTime(utcMs);
  const monthNames = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  final month = monthNames[d.month - 1];
  final day = useArabicDigits ? _arabic(d.day) : '${d.day}'.padLeft(2, '0');
  return '$day $month';
}

String _arabic(int value) {
  const table = '٠١٢٣٤٥٦٧٨٩';
  return value.toString().split('').map((c) => table[int.parse(c)]).join();
}

/// Cairo local time-of-day, 24-hour, e.g. `٣:١٥ م`.
String formatCairoTime(int utcMs, {bool useArabicDigits = false, bool meridiem = true}) {
  final d = cairoDateTime(utcMs);
  final hour = d.hour;
  final suffix = hour < 12 ? 'ص' : 'م';
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  final digits = useArabicDigits ? _arabic(displayHour) : '$displayHour';
  final minutes = useArabicDigits
      ? _arabic(d.minute).padLeft(2, '\u0660')
      : '${d.minute}'.padLeft(2, '0');
  return meridiem ? '$digits:$minutes $suffix' : '$digits:$minutes';
}

/// `YYYY-MM` key of the Cairo month containing [utcMs].
String monthKeyOf(int utcMs) => monthWindowFor(utcMs).key;

/// Offset of [utcMs] from Cairo, formatted as `+03:00`.
String formatOffset(int utcMs) {
  final minutes = offsetMinutesAt(utcMs);
  final sign = minutes < 0 ? '-' : '+';
  final abs = minutes.abs();
  final hours = abs ~/ 60;
  final mins = abs % 60;
  return '$sign${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
}
