/// Device clock versus the server clock.
///
/// The device clock is *never* trusted for ordering or for month boundaries:
/// every write carries `created_at_device` plus `tz_offset_minutes`, and the
/// server stamps `server_received_at`. When the drift is larger than five
/// minutes the app flags new operations (`clock_skew_flag`) and shows a
/// banner, because an operation timestamped in the wrong month would corrupt
/// that month's report.
library;

/// Five minutes, per the product specification.
const int clockSkewThresholdMinutes = 5;

/// Twenty-four hours: an operation may not be dated in the future beyond this.
const int maxFutureSlackMs = 24 * 60 * 60 * 1000;

/// Result of comparing the device clock with `server_time()`.
class ClockSample {
  const ClockSample({
    required this.serverUtcMs,
    required this.deviceUtcMs,
    required this.offsetMs,
    required this.skewed,
  });

  final int serverUtcMs;
  final int deviceUtcMs;

  /// `serverUtcMs - deviceUtcMs`. Positive means the device is behind.
  final int offsetMs;

  final bool skewed;

  int get offsetMinutes => offsetMs ~/ 60000;

  bool get isWithinTolerance => !skewed;
}

ClockSample compareClocks({
  required int serverUtcMs,
  required int deviceUtcMs,
}) {
  final offset = serverUtcMs - deviceUtcMs;
  return ClockSample(
    serverUtcMs: serverUtcMs,
    deviceUtcMs: deviceUtcMs,
    offsetMs: offset,
    skewed: offset.abs() > clockSkewThresholdMinutes * 60000,
  );
}

/// `true` when [utcMs] is more than a day ahead of "now".
bool isTooFarInFuture(int utcMs, {int? nowUtcMs}) {
  final reference = nowUtcMs ?? DateTime.now().millisecondsSinceEpoch;
  return utcMs > reference + maxFutureSlackMs;
}

/// Small helper used by widgets that show "the server says …".
String describeClockSkew(int offsetMs) {
  final minutes = offsetMs.abs() ~/ 60000;
  if (minutes == 0) return 'الساعة مطابقة للسيرفر';
  final direction = offsetMs > 0 ? 'متأخرة' : 'متقدمة';
  return 'ساعة جهازك $direction عن السيرفر بـ $minutes دقيقة';
}
