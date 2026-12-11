import { sha1Bytes } from '../ids/sha1';
import { deterministicBillId, uuidV5, uuidV7, utf8Encode } from '../ids/uuid';

const hex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');

describe('sha1', () => {
  it('matches FIPS vectors', () => {
    expect(hex(sha1Bytes(utf8Encode('abc')))).toBe('a9993e364706816aba3e25717850c26c9cd0d89d');
    expect(hex(sha1Bytes(new Uint8Array(0)))).toBe('da39a3ee5e6b4b0d3255bfef95601890afd80709');
  });
  it('handles multi-block input', () => {
    const msg = 'a'.repeat(1000);
    expect(hex(sha1Bytes(utf8Encode(msg)))).toBe(
      require('crypto').createHash('sha1').update(msg).digest('hex'),
    );
  });
});

describe('uuid v5', () => {
  it('matches the RFC 4122 DNS example', () => {
    expect(uuidV5('6ba7b810-9dad-11d1-80b4-00c04fd430c8', 'python.org')).toBe(
      '886313e1-3b8a-5372-9b90-0c9aee199e5d',
    );
  });
  it('bill id matches the SQL fn_bill_id output for the same input', () => {
    expect(deterministicBillId('tpl', '2026-12')).toBe('96ef6e1a-34be-5ed0-86f0-51a19af4fbb2');
  });
  it('encodes non-ASCII names as UTF-8', () => {
    expect(utf8Encode('ب').length).toBe(2);
  });
});

describe('uuid v7', () => {
  it('sets version and variant bits and orders by time', () => {
    const a = uuidV7(1_700_000_000_000, () => 0.5);
    const b = uuidV7(1_700_000_001_000, () => 0.5);
    expect(a[14]).toBe('7');
    expect(['8', '9', 'a', 'b']).toContain(a[19]);
    expect(a < b).toBe(true);
  });
});
