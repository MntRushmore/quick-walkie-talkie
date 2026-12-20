const MIN_DIGITS = 8;
const MAX_DIGITS = 15;

/** Normalize a user-entered phone number to E.164. Defaults to +1 when no country code is present. */
export function toE164(input: string, defaultCountryCode = "1"): string | null {
  if (typeof input !== "string") return null;
  const trimmed = input.trim();
  if (!trimmed) return null;

  const hasPlus = trimmed.startsWith("+");
  const digits = trimmed.replace(/\D/g, "");
  if (!digits) return null;

  let e164: string;
  if (hasPlus) {
    e164 = `+${digits}`;
  } else if (digits.length === 10) {
    e164 = `+${defaultCountryCode}${digits}`;
  } else if (digits.length === 11 && digits.startsWith(defaultCountryCode)) {
    e164 = `+${digits}`;
  } else if (digits.length >= MIN_DIGITS && digits.length <= MAX_DIGITS) {
    e164 = `+${digits}`;
  } else {
    return null;
  }

  const national = e164.slice(1);
  if (national.length < MIN_DIGITS || national.length > MAX_DIGITS) return null;
  if (!/^[1-9]\d+$/.test(national)) return null;
  return e164;
}

export function maskPhone(e164: string): string {
  if (e164.length < 6) return e164;
  return `${e164.slice(0, 3)}••••${e164.slice(-2)}`;
}
