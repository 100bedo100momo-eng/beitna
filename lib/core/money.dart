/// Pure-Dart money helpers.
///
/// Every amount in the app is a whole number of Egyptian piastres (قرش) held
/// in an [int]. Floating point numbers are never used for money: a double
/// cannot represent 0.1 piastre exactly, so two devices could disagree by a
/// piastre after a split. Percentages are converted once, inside
/// [allocateByPercentages], where the remainder is distributed deterministically.
library;

/// A whole-piastre amount.
class Money {
  const Money(this.minor);

  /// Zero piastres.
  static const Money zero = Money(0);

  final int minor;

  bool get isZero => minor == 0;
  bool get isNegative => minor < 0;
  bool get isPositive => minor > 0;
  Money get abs => Money(minor.abs());

  Money operator +(Money other) => Money(minor + other.minor);
  Money operator -(Money other) => Money(minor - other.minor);
  Money operator *(int factor) => Money(minor * factor);
  Money get negated => Money(-minor);
  @override
  bool operator ==(Object other) => other is Money && other.minor == minor;
  bool operator <(Money other) => minor < other.minor;
  bool operator >(Money other) => minor > other.minor;
  @override
  int get hashCode => minor;
  @override
  String toString() => minor.toString();
}

/// Builds a [Money] from user input such as `1,500`, `1٬500`, `1500 جنيه`
/// or `٠٥٠٠`.
Money moneyFrom(String raw) => Money(parseMinor(raw));

/// Parses [raw] into a whole number of piastres.
///
/// Accepted: optional leading `+`, `-` or U+2212 minus, thousands separators
/// (`,` `٬` U+066C, spaces, U+00A0), Latin digits `0-9`, Arabic-Indic digits
/// `٠-٩` and the extended digits `۰-۹`.
///
/// Throws [FormatException] for anything else (letters, stray signs, empty
/// input). `parseMinorOrNull` is the non-throwing variant used on soft
/// keyboards.
int parseMinor(String raw) {
  var text = raw.trim();
  if (text.isEmpty) {
    throw const FormatException('Amount is empty');
  }
  var negative = false;
  final first = text[0];
  if (first == '-' || first == '\u2212') {
    negative = true;
    text = text.substring(1);
  } else if (first == '+') {
    text = text.substring(1);
  }
  final digits = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x2C || // ,
        code == 0x66C || // ٬
        code == 0x20 ||
        code == 0xA0) {
      continue;
    }
    final value = _digitValue(code);
    if (value < 0) {
      throw FormatException('Invalid character "${text[i]}" in amount "$raw"');
    }
    digits.write(value);
  }
  if (digits.isEmpty) {
    throw const FormatException('Amount has no digits');
  }
  final value = int.tryParse(digits.toString());
  if (value == null) {
    throw FormatException('Amount "$raw" is not a number');
  }
  // Guard against accidental huge values (a single cell cannot hold more).
  if (value > 1000000000000) {
    throw FormatException('Amount "$raw" is out of range');
  }
  return negative ? -value : value;
}

/// Like [parseMinor] but returns `null` instead of throwing.
int? tryParseMinor(String raw) {
  try {
    return parseMinor(raw);
  } on FormatException {
    return null;
  }
}

int _digitValue(int code) {
  if (code >= 0x30 && code <= 0x39) return code - 0x30; // 0-9
  if (code >= 0x660 && code <= 0x669) return code - 0x660; // ٠-٩
  if (code >= 0x6F0 && code <= 0x6F9) return code - 0x6F0; // ۰-۹
  return -1;
}

String _arabicDigit(int digit) {
  const table = '٠١٢٣٤٥٦٧٨٩';
  if (digit < 0 || digit > 9) return digit.toString();
  return table[digit];
}

/// Formats [minor] digit by digit (no `toStringAsFixed`, no `double`).
///
/// `useArabicDigits` switches to Arabic-Indic digits and `٬` grouping.
/// `showSign` keeps a leading `+` for positive values (used in reports).
/// `withCurrency` prefixes `ج.م`.
String formatMinor(
  int minor, {
  bool useArabicDigits = false,
  bool showSign = false,
  bool withCurrency = false,
}) {
  final negative = minor < 0;
  final source = minor.abs().toString();
  final buffer = StringBuffer();
  if (negative || showSign) {
    buffer.write(negative ? '\u2212' : '+');
  }
  if (withCurrency) {
    buffer.write(useArabicDigits ? 'ج.م ' : 'EGP ');
  }
  final length = source.length;
  for (var i = 0; i < length; i++) {
    if (i > 0 && (length - i) % 3 == 0) {
      buffer.write(useArabicDigits ? '\u066C' : ',');
    }
    if (useArabicDigits) {
      buffer.write(_arabicDigit(int.parse(source[i])));
    } else {
      buffer.write(source[i]);
    }
  }
  return buffer.toString();
}

/// `formatMinor` with the `جنيه` suffix, e.g. `١٬٥٠٠ جنيه`.
String formatMoney(
  int minor, {
  bool useArabicDigits = false,
  bool showSign = false,
}) {
  final body = formatMinor(
    minor,
    useArabicDigits: useArabicDigits,
    showSign: showSign,
  );
  return '$body جنيه';
}

/// Converts a Latin-digit string to Arabic-Indic digits (or back).
String digitsToArabic(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final code = input.codeUnitAt(i);
    if (code >= 0x30 && code <= 0x39) {
      buffer.write(_arabicDigit(code - 0x30));
    } else {
      buffer.write(input[i]);
    }
  }
  return buffer.toString();
}

/// Converts Arabic-Indic digits to Latin digits, leaving everything else.
String digitsToLatin(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final code = input.codeUnitAt(i);
    if (code >= 0x660 && code <= 0x669) {
      buffer.write((code - 0x660).toString());
    } else if (code >= 0x6F0 && code <= 0x6F9) {
      buffer.write((code - 0x6F0).toString());
    } else {
      buffer.write(input[i]);
    }
  }
  return buffer.toString();
}

/// `true` when [text] looks like an amount the user can still type (digits
/// and separators only). Used to decide whether the numeric keypad shows.
bool looksLikeAmount(String text) {
  if (text.isEmpty) return true;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    final digit = _digitValue(code);
    if (digit >= 0) continue;
    if (code == 0x2C || code == 0x66C || code == 0x20 || code == 0xA0) continue;
    if (i == 0 && (code == 0x2B || code == 0x2D || code == 0x2212)) continue;
    return false;
  }
  return true;
}

/// Human friendly summary used by reports: `١٬٢٥٠ جنيه`.
String moneyLabel(int minor, {bool useArabicDigits = false}) =>
    formatMoney(minor, useArabicDigits: useArabicDigits);
