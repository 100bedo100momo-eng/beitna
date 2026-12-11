/**
 * Money is an integer count of piastres (قرش). Never floats.
 * 100 piastres = 1 جنيه.
 */
export type Minor = number;

const ARABIC_DIGITS = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/** Parses a decimal string such as "200", "200.5" or "١٢٣٫٥٠" into piastres without floats. */
export function parseMinor(input: string): Minor {
  const normalized = input
    .trim()
    .replace(/[٠-٩]/g, (d) => String(ARABIC_DIGITS.indexOf(d)))
    .replace(/٫/g, '.')
    .replace(/,/g, '');
  const match = /^(-?)(\d+)(?:\.(\d{1,2}))?$/.exec(normalized);
  if (!match) throw new Error(`مبلغ غير صالح: ${input}`);
  const sign = match[1] === '-' ? -1 : 1;
  const whole = Number(match[2]);
  const fraction = match[3] ? Number(match[3].padEnd(2, '0')) : 0;
  const result = sign * (whole * 100 + fraction);
  if (!Number.isSafeInteger(result)) throw new Error('المبلغ خارج النطاق');
  return result;
}

/** Formats piastres as Egyptian pounds, e.g. 20000 → "٢٠٠ جنيه", 20050 → "٢٠٠٫٥٠ جنيه". */
export function formatEgp(minor: Minor, arabicDigits = true): string {
  const sign = minor < 0 ? '-' : '';
  const abs = Math.abs(minor);
  const whole = Math.floor(abs / 100);
  const frac = abs % 100;
  const wholeText = groupThousands(String(whole));
  const body = frac === 0 ? wholeText : `${wholeText}.${String(frac).padStart(2, '0')}`;
  const text = `${sign}${body} جنيه`;
  return arabicDigits ? toArabicDigits(text) : text;
}

function groupThousands(digits: string): string {
  return digits.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
}

function toArabicDigits(text: string): string {
  return text.replace(/\d/g, (d) => ARABIC_DIGITS[Number(d)] ?? d).replace(/\./g, '٫').replace(/,/g, '٬');
}
