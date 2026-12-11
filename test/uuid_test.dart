import 'package:baytna/core/ids/uuid_v5.dart';
import 'package:baytna/core/ids/uuid_v7.dart';
import 'package:baytna/core/ids/uuid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('v7 ids are unique, ordered and carry the version', () {
    final ids = <String>[
      UuidV7.next(),
      UuidV7.next(),
      UuidV7.next(),
    ];
    expect(ids.toSet().length, 3);
    for (final id in ids) {
      expect(isUuid(id), isTrue);
      expect(UuidV7.isV7(id), isTrue);
    }
    expect(UuidV7.timestampMs(ids.first)! <= UuidV7.timestampMs(ids.last)!, isTrue);
  });

  test('v5 is deterministic and RFC 4122 conformant', () {
    final first = deterministicBillId('template-123', '2026-03');
    final second = deterministicBillId('template-123', '2026-03');
    final other = deterministicBillId('template-123', '2026-04');
    expect(first, second);
    // Reference value: Python `uuid.uuid5(NAMESPACE, 'template-123|2026-03')`.
    expect(first, 'd4baa4ce-6c7f-5f6b-a78c-ada8e0636200');
    expect(first, isNot(other));
    expect(uuidVersion(first), 5);
  });

  test('uuid helpers round-trip', () {
    const value = '123e4567-e89b-12d3-a456-426614174000';
    expect(formatUuidBytes(parseUuidBytes(value)), value);
    expect(isUuid('not-a-uuid'), isFalse);
  });
}
