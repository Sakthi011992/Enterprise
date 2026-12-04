import { AuthUser } from '../../common/decorators/current-user.decorator';
import { levelAtLeast } from '../../common/permissions/catalog';
import { localParts } from '../../common/pricing/business-date';
import { zonedInstant } from '../reservations/reservation-math';
import { DATE_RE } from '../reservations/reservation-time';

/** Helpers shared by the Phase 8 H-B services. Pure; no I/O. */

export { DATE_RE };

export const DAY_MS = 86_400_000;
export const MIN_MS = 60_000;

/** `@db.Date` value (UTC midnight) to "YYYY-MM-DD". */
export const isoOf = (d: Date): string => d.toISOString().slice(0, 10);

/** Whole days from `a` to `b` ("YYYY-MM-DD"). */
export function diffDays(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / DAY_MS);
}

/** Outlet-local "HH:MM" of an instant. */
export function localHHMM(at: Date, tz: string): string {
  const p = localParts(at, tz);
  return `${String(p.hour).padStart(2, '0')}:${String(p.minute).padStart(2, '0')}`;
}

/** Outlet-local calendar date of an instant. */
export function localIso(at: Date, tz: string): string {
  const p = localParts(at, tz);
  return `${String(p.year).padStart(4, '0')}-${String(p.month).padStart(2, '0')}-${String(p.day).padStart(2, '0')}`;
}

export const DOW = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
export const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** "Fri 20 Nov" for "2026-11-20". */
export function prettyDate(iso: string): string {
  const [y, m, d] = iso.split('-').map(Number);
  return `${DOW[new Date(Date.UTC(y, m - 1, d)).getUTCDay()]} ${d} ${MONTHS[m - 1]}`;
}

/** "16 Nov" for "2026-11-16". */
export function shortDate(iso: string): string {
  const [, m, d] = iso.split('-').map(Number);
  return `${d} ${MONTHS[m - 1]}`;
}

/** Whole minutes between two instants. */
export const minutesBetween = (a: Date, b: Date): number => Math.round((b.getTime() - a.getTime()) / MIN_MS);

/** True when the caller holds `key` at EDIT. */
export function canEdit(auth: Pick<AuthUser, 'permissions'>, key: string): boolean {
  const grant = auth.permissions?.[key];
  return !!grant && levelAtLeast(grant.level, 'EDIT');
}

/** Midnight-based instant of a local date, used for query windows. */
export const startOfLocalDay = (iso: string, tz: string): Date => zonedInstant(iso, 0, tz);

/** Display name of a user row. */
export const nameOf = (u: { displayName?: string | null; username: string } | undefined | null): string =>
  u?.displayName?.trim() || u?.username || 'Unknown';

/** Decimal-ish value to a JSON number (2 dp). */
export const num = (v: { toString(): string } | number | null | undefined): number =>
  v === null || v === undefined ? 0 : Math.round(Number(v.toString()) * 100) / 100;
