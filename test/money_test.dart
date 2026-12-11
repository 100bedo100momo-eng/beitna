import 'package:baytna/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('parse accepts digits, separators and Arabic digits', () {
      expect(parseMinor('1500'), 1500);
      expect(parseMinor('1,500'), 1500);
      expect(parseMinor('1٬500'), 1500);
      expect(parseMinor('١٬٥٠٠'), 1500);
      expect(() => parseMinor('1500 جنيه'), throwsFormatException);
    });

    test('parse rejects letters and empty input', () {
      expect(() => parseMinor(''), throwsFormatException);
      expect(() => parseMinor('abc'), throwsFormatException);
      expect(() => parseMinor('-'), throwsFormatException);
    });

    test('keeps the sign and rejects absurd values', () {
      expect(parseMinor('-1500'), -1500);
      expect(parseMinor('\u2212750'), -750);
      expect(() => parseMinor('999999999999999'), throwsFormatException);
    });

    test('formats digit by digit', () {
      expect(formatMinor(1500), '1,500');
      expect(formatMinor(1500, useArabicDigits: true), '١٬٥٠٠');
      expect(formatMinor(-1500), '\u22121,500');
      expect(formatMinor(-1500, showSign: true), '\u22121,500');
      expect(formatMinor(1500, showSign: true), '+1,500');
      expect(formatMoney(1500, useArabicDigits: true), '١٬٥٠٠ جنيه');
    });

    test('converts digit systems', () {
      expect(digitsToArabic('1234'), '١٢٣٤');
      expect(digitsToLatin('١٢٣٤'), '1234');
      expect(digitsToArabic('12a4'), '١٢a٤');
    });

    test('money arithmetic stays integral', () {
      expect(const Money(10) + const Money(5), const Money(15));
      expect(const Money(10) - const Money(20), const Money(-10));
      expect(const Money(3) * 4, const Money(12));
      expect(const Money(-3).negated, const Money(3));
    });
  });
}
