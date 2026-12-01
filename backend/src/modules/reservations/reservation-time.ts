import { businessDateFor } from '../../common/pricing/business-date';
import type { ReservationConfigValue } from '../reservation-config/reservation-config.types';
import { slotsFor, zonedInstant } from './reservation-math';

/** Pure date helpers for bookings. No I/O. */

export const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

/** "2026-11-30" + n days. */
export function addDays(isoDate: string, n: number): string {
  const [y, m, d] = isoDate.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}

/** Calendar date of the instant in the outlet's time zone. */
export function localDate(at: Date, tz: string): string {
  return businessDateFor(at, tz, '00:00');
}

/**
 * The service day (the day the evening opens on) whose bookable slots contain `start`, or null when `start` is
 * outside opening hours. An evening that closes after midnight belongs to the day it opened.
 */
export function serviceDayOf(start: Date, cfg: ReservationConfigValue, tz: string): string | null {
  const d0 = localDate(start, tz);
  for (const d of [d0, addDays(d0, -1)]) {
    const slots = slotsFor(d, cfg, tz);
    if (slots.length && slots[0].getTime() <= start.getTime() && start.getTime() <= slots[slots.length - 1].getTime()) return d;
  }
  return null;
}

/** True when `start` is exactly one of the slot starts of its service day. */
export function isOnSlotGrid(start: Date, cfg: ReservationConfigValue, tz: string): boolean {
  const day = serviceDayOf(start, cfg, tz);
  return day !== null && slotsFor(day, cfg, tz).some((s) => s.getTime() === start.getTime());
}

/** The business day (05:00 to 05:00) of `date` as [from, to). */
export function businessDayWindow(date: string, tz: string): { from: Date; to: Date } {
  return { from: zonedInstant(date, 5 * 60, tz), to: zonedInstant(date, 29 * 60, tz) };
}
