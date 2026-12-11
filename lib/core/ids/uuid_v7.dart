/// RFC 9562 UUIDv7: a 48-bit millisecond timestamp followed by random bits.
///
/// Generated on the device *before* the write, so a queued operation keeps a
/// stable id across retries, offline sessions and reinstalls. The id also
/// sorts chronologically, which keeps the ledger readable and makes
/// `ORDER BY occurred_at, id` stable.
library;

import 'dart:math';

import 'uuid.dart';

/// Monotonic counter: when two ids are created in the same millisecond the
/// counter is incremented instead of drawing fresh random bits, so ids stay
/// unique and ordered.
class UuidV7 {
  static int _lastMs = -1;
  static int _counter = 0;
  static final Random _random = Random.secure();

  /// Returns a new v7 UUID string.
  static String next({DateTime? clock}) {
    final now = clock ?? DateTime.now();
    final ms = now.millisecondsSinceEpoch;
    if (ms > _lastMs) {
      _lastMs = ms;
      _counter = _random.nextInt(4096);
    } else {
      _counter = (_counter + 1) & 0xFFF;
      if (_counter == 0) {
        // Counter wrapped inside the same millisecond: nudge the timestamp.
        _lastMs += 1;
      }
    }
    final bytes = List<int>.filled(16, 0);
    var value = ms;
    for (var i = 5; i >= 0; i--) {
      bytes[i] = value & 0xFF;
      value >>= 8;
    }
    bytes[6] = (bytes[6] & 0x0F) | 0x70; // version 7
    bytes[8] = (bytes[8] & 0x3F) | 0x80; // RFC 4122 variant
    bytes[7] = (bytes[7] & 0x0F) | ((_counter >> 8) & 0xF);
    bytes[9] = _counter & 0xFF;
    for (var i = 10; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return formatUuidBytes(bytes);
  }

  /// `true` when [uuid] is a version 7 identifier.
  static bool isV7(String uuid) {
    if (!isUuid(uuid)) return false;
    final bytes = parseUuidBytes(uuid);
    return ((bytes[6] >> 4) & 0xF) == 7 && (bytes[8] & 0x80) != 0;
  }

  /// Milliseconds since epoch encoded in [uuid], or `null`.
  static int? timestampMs(String uuid) {
    if (!isUuid(uuid)) return null;
    final bytes = parseUuidBytes(uuid);
    if (((bytes[6] >> 4) & 0xF) != 7) return null;
    var value = 0;
    for (var i = 0; i < 6; i++) {
      value = (value << 8) | bytes[i];
    }
    return value;
  }
}
