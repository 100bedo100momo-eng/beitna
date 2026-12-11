import 'package:baytna/core/time/billing_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('billing clock', () {
    test('month bounds use Cairo time and cross DST safely', () {
      final march = monthWindowFor(DateTime.utc(2026, 3, 15).millisecondsSinceEpoch);
      expect(march.year, 2026);
      expect(march.month, 3);
      expect(march.key, '2026-03');
      expect(march.startUtcMs, DateTime.utc(2026, 2, 28, 22).millisecondsSinceEpoch);
      expect(march.endUtcMs, DateTime.utc(2026, 3, 31, 22).millisecondsSinceEpoch);
      expect(isWithinWindow(march, march.startUtcMs), isTrue);
      expect(isWithinWindow(march, march.endUtcMs - 1), isTrue);
      expect(isWithinWindow(march, march.endUtcMs), isFalse);
    });

    test('clamps day 31 to shorter months', () {
      expect(clampDayToMonth(2026, 2, 31), 28);
      expect(clampDayToMonth(2024, 2, 31), 29);
      expect(clampDayToMonth(2026, 4, 31), 30);
      expect(clampDayToMonth(2026, 3, 31), 31);
      expect(clampDayToMonth(2026, 3, 0), 1);
    });

    test('offset follows the Egyptian DST rules', () {
      // صيف ٢٠٢٦: آخر جمعة أبريل = ٢٤ أبريل.
      expect(offsetMinutesAt(DateTime.utc(2026, 4, 1).millisecondsSinceEpoch), 120);
      expect(offsetMinutesAt(DateTime.utc(2026, 4, 25).millisecondsSinceEpoch), 180);
      expect(offsetMinutesAt(DateTime.utc(2026, 10, 1).millisecondsSinceEpoch), 180);
      expect(offsetMinutesAt(DateTime.utc(2026, 11, 1).millisecondsSinceEpoch), 120);
      expect(isDaylightSaving(DateTime.utc(2026, 7, 1).millisecondsSinceEpoch), isTrue);
    });

    test('midnight stays on the correct side of a DST boundary', () {
      // ٢٤ أبريل ٢٠٢٦ ٠٠:٠٠ محليًا = ٢٣ أبريل ٢٢:٠٠ UTC.
      expect(cairoToUtcMs(2026, 4, 24), DateTime.utc(2026, 4, 23, 22).millisecondsSinceEpoch);
      expect(cairoDateTime(DateTime.utc(2026, 4, 24, 1).millisecondsSinceEpoch).hour, 4);
    });

    test('reports formatting', () {
      final stamp = DateTime.utc(2026, 3, 9, 15, 5).millisecondsSinceEpoch;
      expect(formatCairoDate(stamp), '09 مارس');
      // 15:05 UTC is 17:05 in Cairo (UTC+2 in March).
      expect(formatCairoTime(stamp, useArabicDigits: true), '٥:٠٥ م');
      expect(formatOffset(stamp), '+02:00');
    });

    test('previous month and previous year windows', () {
      final march = monthWindowFor(DateTime.utc(2026, 3, 15).millisecondsSinceEpoch);
      expect(march.previous.key, '2026-02');
      expect(march.previousYear.key, '2025-03');
    });
  });
}
