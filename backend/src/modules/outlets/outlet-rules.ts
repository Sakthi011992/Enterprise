import { apiError } from '../../common/filters/api-error';

export const GSTIN_RE = /^[0-9]{2}[A-Z0-9]{13}$/;
const STATE_RE = /^[0-9]{2}$/;

/**
 * undefined = unchanged, null or blank = cleared, otherwise the upper-cased GSTIN. A GSTIN that does not match
 * `^[0-9]{2}[A-Z0-9]{13}$` is 400 GSTIN_INVALID.
 */
export function normalizeGstin(value: string | null | undefined): string | null | undefined {
  if (value === undefined) return undefined;
  if (value === null || value.trim() === '') return null;
  const gstin = value.trim().toUpperCase();
  if (!GSTIN_RE.test(gstin)) {
    throw apiError(400, 'GSTIN_INVALID', 'GSTIN must be 15 characters: 2 digits, then 13 letters or digits', { gstin });
  }
  return gstin;
}

/**
 * The state code to store. An explicit code wins (checked to be 2 digits); otherwise a new GSTIN sets it from its first
 * 2 digits; otherwise it is left alone (undefined). null clears it.
 */
export function resolveStateCode(
  stateCode: string | null | undefined,
  gstin: string | null | undefined,
): string | null | undefined {
  if (stateCode !== undefined) {
    if (stateCode === null || stateCode.trim() === '') return gstin ? gstin.slice(0, 2) : null;
    const code = stateCode.trim();
    if (!STATE_RE.test(code)) throw apiError(400, 'STATE_CODE_INVALID', 'stateCode must be 2 digits', { stateCode });
    return code;
  }
  return gstin ? gstin.slice(0, 2) : undefined;
}

/** A `YYYY-MM-DD` agreement start date as a UTC date; 400 DATE_INVALID for an impossible one (2026-02-31). */
export function parseDateOnly(value: string): Date {
  const d = new Date(`${value}T00:00:00Z`);
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== value) {
    throw apiError(400, 'DATE_INVALID', `Invalid date: ${value}`);
  }
  return d;
}
