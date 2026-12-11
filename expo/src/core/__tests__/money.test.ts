import { formatEgp, parseMinor } from '../money/money';

describe('money', () => {
  it('parses whole and fractional amounts without floats', () => {
    expect(parseMinor('200')).toBe(20000);
    expect(parseMinor('200.5')).toBe(20050);
    expect(parseMinor('0.07')).toBe(7);
    expect(parseMinor('-12.30')).toBe(-1230);
  });

  it('parses Arabic digits and decimal separator', () => {
    expect(parseMinor('٢٠٠٫٥٠')).toBe(20050);
  });

  it('rejects malformed input', () => {
    expect(() => parseMinor('1.234')).toThrow();
    expect(() => parseMinor('abc')).toThrow();
  });

  it('formats in Egyptian pounds with Arabic digits', () => {
    expect(formatEgp(20000)).toBe('٢٠٠ جنيه');
    expect(formatEgp(20050)).toBe('٢٠٠٫٥٠ جنيه');
    expect(formatEgp(123456789)).toBe('١٬٢٣٤٬٥٦٧٫٨٩ جنيه');
    expect(formatEgp(20000, false)).toBe('200 جنيه');
  });
});
