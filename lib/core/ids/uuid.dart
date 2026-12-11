/// UUID helpers shared by the v7 (client generated) and v5 (deterministic
/// bill ids) generators. Both produce the canonical lowercase hyphenated form
/// expected by Postgres `uuid` columns.
library;

const int _uuidLength = 16;

/// Formats 16 raw bytes as `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`.
String formatUuidBytes(List<int> bytes) {
  if (bytes.length != _uuidLength) {
    throw ArgumentError.value(bytes.length, 'bytes', 'Expected 16 bytes');
  }
  final hex = StringBuffer();
  for (var i = 0; i < 16; i++) {
    hex.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  final text = hex.toString();
  return '${text.substring(0, 8)}-${text.substring(8, 12)}-'
      '${text.substring(12, 16)}-${text.substring(16, 20)}-'
      '${text.substring(20, 32)}';
}

/// Parses a UUID string (with or without hyphens, any case) into 16 bytes.
List<int> parseUuidBytes(String input) {
  final cleaned = input.toLowerCase().replaceAll('-', '');
  if (cleaned.length != 32) {
    throw FormatException('"$input" is not a UUID');
  }
  final bytes = <int>[];
  for (var i = 0; i < 32; i += 2) {
    final byte = int.tryParse(cleaned.substring(i, i + 2), radix: 16);
    if (byte == null) {
      throw FormatException('"$input" is not a UUID');
    }
    bytes.add(byte);
  }
  return bytes;
}

/// `true` when [value] is a UUID string.
bool isUuid(String value) {
  try {
    parseUuidBytes(value);
    return true;
  } on FormatException {
    return false;
  }
}

/// Version and variant of [input] (`4` for v4, `5` for v5, …).
int? uuidVersion(String input) {
  final bytes = parseUuidBytes(input);
  return (bytes[6] >> 4) & 0xF;
}
