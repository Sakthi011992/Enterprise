import { localParts, parseHHMM } from '../../common/pricing/business-date';
import { parseReply } from '../queue/queue-math';
import type { ReservationConfigValue } from '../reservation-config/reservation-config.types';

/** Pure reservation maths (docs/phase-6/PLAN.md 2.3). No I/O, no Prisma. */

const MIN_MS = 60_000;
const DAY_MIN = 1440;

/** Statuses that hold a table. */
export const ACTIVE_RESERVATION_STATUSES = ['UNCONFIRMED', 'CONFIRMED', 'SEATED'] as const;

/** UTC offset of `tz` at the instant, in ms (local wall clock minus UTC). */
function offsetMs(instant: number, tz: string): number {
  const p = localParts(new Date(instant), tz);
  return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - Math.floor(instant / MIN_MS) * MIN_MS;
}

/**
 * The instant at which the wall clock in `tz` reads `isoDate` + `minutes` (minutes since local midnight; may
 * exceed 1439, which rolls into the next day). Handles zones with DST by re-checking the offset once.
 */
export function zonedInstant(isoDate: string, minutes: number, tz: string): Date {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(isoDate);
  if (!m) throw new Error(`Invalid date: ${isoDate}`);
  const wall = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])) + minutes * MIN_MS;
  let utc = wall - offsetMs(wall, tz);
  const again = wall - offsetMs(utc, tz);
  if (again !== utc) utc = again;
  return new Date(utc);
}

/**
 * Slot start times for the booking day `date` ("YYYY-MM-DD", the day the service starts on): from opening to
 * closing minus `lastBookingBeforeCloseMinutes`, every `slotMinutes`. A close at or before the open time is after
 * midnight and still belongs to the opening day. A day without opening hours has no slots.
 */
export function slotsFor(date: string, cfg: ReservationConfigValue, tz: string): Date[] {
  const [y, mo, d] = date.split('-').map(Number);
  const weekday = new Date(Date.UTC(y, mo - 1, d)).getUTCDay();
  const hours = cfg.openingHours.find((h) => h.day === weekday);
  if (!hours) return [];
  const open = parseHHMM(hours.open);
  let close = parseHHMM(hours.close);
  if (close <= open) close += DAY_MIN;
  const last = close - cfg.lastBookingBeforeCloseMinutes;
  const slots: Date[] = [];
  for (let t = open; t <= last; t += cfg.slotMinutes) slots.push(zonedInstant(date, t, tz));
  return slots;
}

/** Half-open interval overlap: [aStart, aEnd) and [bStart, bEnd). Touching intervals do not overlap. */
export function overlaps(aStart: Date, aEnd: Date, bStart: Date, bEnd: Date): boolean {
  return aStart.getTime() < bEnd.getTime() && bStart.getTime() < aEnd.getTime();
}

export interface FitTable {
  id: string;
  seats: number;
  areaId: string | null;
  active: boolean;
}

/**
 * The single free, active table with the fewest seats that is at least `partySize`, preferring the requested area
 * (any area when none fits there or no area is requested). Null when nothing fits: the host joins tables by hand.
 */
export function fitTables(
  partySize: number,
  areaId: string | null,
  tables: FitTable[],
  busyTableIds: Set<string>,
): string[] | null {
  const free = tables.filter((t) => t.active && !busyTableIds.has(t.id) && t.seats >= partySize);
  const smallest = (list: FitTable[]) => list.reduce<FitTable | null>((best, t) => (best === null || t.seats < best.seats ? t : best), null);
  const pick = (areaId ? smallest(free.filter((t) => t.areaId === areaId)) : null) ?? smallest(free);
  return pick ? [pick.id] : null;
}

export interface ReservationSlice {
  status: string;
  startAt: Date;
  endAt: Date;
  tableIds: string[];
}

export interface SlotAvailability {
  start: Date;
  available: boolean;
  /** The table `fitTables` chose for the slot (empty when unavailable). Extra to the contract. */
  suggestedTableIds: string[];
}

/**
 * Per slot of `date`: available when `fitTables` finds a table with no overlapping active reservation
 * (UNCONFIRMED / CONFIRMED / SEATED) for [start, start + durationMinutes). Reservations without tables block nothing.
 */
export function slotAvailability(
  date: string,
  partySize: number,
  areaId: string | null,
  cfg: ReservationConfigValue,
  tables: FitTable[],
  reservations: ReservationSlice[],
  tz: string,
): SlotAvailability[] {
  const active = reservations.filter((r) => (ACTIVE_RESERVATION_STATUSES as readonly string[]).includes(r.status));
  return slotsFor(date, cfg, tz).map((start) => {
    const end = new Date(start.getTime() + cfg.durationMinutes * MIN_MS);
    const busy = new Set<string>();
    for (const r of active) {
      if (overlaps(start, end, r.startAt, r.endAt)) r.tableIds.forEach((id) => busy.add(id));
    }
    const fit = fitTables(partySize, areaId, tables, busy);
    return { start, available: fit !== null, suggestedTableIds: fit ?? [] };
  });
}

/** Deposit for a booking: `partySize x depositPerPerson` from `depositFromParty` up (0 = never; 0 below). */
export function depositFor(partySize: number, cfg: ReservationConfigValue): number {
  if (cfg.depositFromParty <= 0 || partySize < cfg.depositFromParty) return 0;
  return Math.round((partySize * cfg.depositPerPerson + Number.EPSILON) * 100) / 100;
}

export type ReservationReply = 'CONFIRM' | 'CANCEL' | 'STATUS' | 'UNKNOWN';

/** Classifies an inbound text for a booking. CANCEL and STATUS use the same words as the queue. */
export function parseReservationReply(text: string): ReservationReply {
  const t = (text ?? '').trim().replace(/\s+/g, ' ').toUpperCase();
  if (['CONFIRM', 'YES', 'Y', 'OK'].includes(t)) return 'CONFIRM';
  const r = parseReply(t);
  return r === 'CANCEL' || r === 'STATUS' ? r : 'UNKNOWN';
}
