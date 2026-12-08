import { apiError } from '../../../common/filters/api-error';
import { parseHHMM } from '../../../common/pricing/business-date';
import { OpeningHour } from '../online-math';

/** Fields that only make sense for own online ordering (kind OWN); other kinds refuse them. */
export const OWN_ONLY_FIELDS = [
  'pickupEnabled',
  'deliveryEnabled',
  'deliveryPincodes',
  'deliveryFee',
  'freeDeliveryAbove',
  'minOrder',
  'packagingCharge',
  'deliveryMinutes',
  'scheduleDays',
] as const;

/** `[{ day: 0..6, open: "HH:MM", close: "HH:MM" }]`, outlet-local; `null` clears the hours (always open). */
export function validateHours(raw: unknown): OpeningHour[] | null {
  if (raw === null) return null;
  const bad = (why: string) => apiError(400, 'HOURS_INVALID', `Opening hours are invalid: ${why}`);
  if (!Array.isArray(raw)) throw bad('expected a list');
  if (raw.length > 70) throw bad('too many windows');
  return raw.map((w, i): OpeningHour => {
    const o = (w && typeof w === 'object' ? w : {}) as Record<string, unknown>;
    if (typeof o.day !== 'number' || !Number.isInteger(o.day) || o.day < 0 || o.day > 6) throw bad(`window ${i + 1} needs day 0 to 6`);
    if (typeof o.open !== 'string' || typeof o.close !== 'string') throw bad(`window ${i + 1} needs open and close as HH:MM`);
    try {
      parseHHMM(o.open);
      parseHHMM(o.close);
    } catch {
      throw bad(`window ${i + 1} needs open and close as HH:MM`);
    }
    return { day: o.day, open: o.open, close: o.close };
  });
}

/** Six-digit pincodes, de-duplicated. */
export function validatePincodes(raw: string[]): string[] {
  for (const p of raw) {
    if (!/^\d{6}$/.test(p)) throw apiError(400, 'PINCODE_INVALID', `"${p}" is not a 6-digit pincode`, { pincode: p });
  }
  return [...new Set(raw)];
}
