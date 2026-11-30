import { DEFAULT_RESERVATION_CONFIG, ReservationConfigValue } from '../reservation-config/reservation-config.types';
import {
  depositFor,
  fitTables,
  overlaps,
  parseReservationReply,
  slotAvailability,
  slotsFor,
  zonedInstant,
} from './reservation-math';

const TZ = 'Asia/Kolkata';
const cfg = (over: Partial<ReservationConfigValue> = {}): ReservationConfigValue => ({
  ...JSON.parse(JSON.stringify(DEFAULT_RESERVATION_CONFIG)),
  ...over,
});
const at = (iso: string) => new Date(iso);

describe('zonedInstant', () => {
  it('converts local wall time to UTC for a fixed-offset zone', () => {
    expect(zonedInstant('2026-12-05', 18 * 60, TZ).toISOString()).toBe('2026-12-05T12:30:00.000Z');
  });
  it('rolls minutes past midnight into the next day', () => {
    expect(zonedInstant('2026-12-05', 25 * 60, TZ).toISOString()).toBe('2026-12-05T19:30:00.000Z');
  });
  it('is correct across DST (New York)', () => {
    expect(zonedInstant('2026-01-15', 20 * 60, 'America/New_York').toISOString()).toBe('2026-01-16T01:00:00.000Z');
    expect(zonedInstant('2026-07-15', 20 * 60, 'America/New_York').toISOString()).toBe('2026-07-16T00:00:00.000Z');
    // The day DST starts (8 Mar 2026): 20:00 is already EDT.
    expect(zonedInstant('2026-03-08', 20 * 60, 'America/New_York').toISOString()).toBe('2026-03-09T00:00:00.000Z');
    // 03:00 on the same day, just after the jump.
    expect(zonedInstant('2026-03-08', 3 * 60, 'America/New_York').toISOString()).toBe('2026-03-08T07:00:00.000Z');
  });
  it('rejects a bad date', () => {
    expect(() => zonedInstant('5 Dec', 0, TZ)).toThrow();
  });
});

describe('slotsFor', () => {
  it('lists slots from open to close minus the last-booking margin, past midnight', () => {
    // 18:00 to 01:00, last booking 60 min before close: 18:00 .. 24:00 every 30 min = 13 slots.
    const slots = slotsFor('2026-12-05', cfg(), TZ);
    expect(slots).toHaveLength(13);
    expect(slots[0].toISOString()).toBe('2026-12-05T12:30:00.000Z'); // 18:00 IST
    expect(slots[12].toISOString()).toBe('2026-12-05T18:30:00.000Z'); // 00:00 IST on the 6th, still the 5th's service
  });
  it('follows slotMinutes and the margin', () => {
    expect(slotsFor('2026-12-05', cfg({ slotMinutes: 60 }), TZ)).toHaveLength(7);
    expect(slotsFor('2026-12-05', cfg({ slotMinutes: 15, lastBookingBeforeCloseMinutes: 0 }), TZ)).toHaveLength(29);
  });
  it('handles a same-day close and a day without hours', () => {
    const c = cfg({ openingHours: [{ day: 6, open: '12:00', close: '15:00' }] });
    const slots = slotsFor('2026-12-05', c, TZ); // 5 Dec 2026 is a Saturday
    expect(slots.map((s) => s.toISOString())).toEqual(['2026-12-05T06:30:00.000Z', '2026-12-05T07:00:00.000Z', '2026-12-05T07:30:00.000Z', '2026-12-05T08:00:00.000Z', '2026-12-05T08:30:00.000Z']);
    expect(slotsFor('2026-12-06', c, TZ)).toEqual([]);
  });
  it('treats equal open and close as a full day', () => {
    const c = cfg({ openingHours: [{ day: 6, open: '10:00', close: '10:00' }], slotMinutes: 60, lastBookingBeforeCloseMinutes: 0 });
    expect(slotsFor('2026-12-05', c, TZ)).toHaveLength(25);
  });
  it('returns nothing when the margin exceeds the opening window', () => {
    expect(slotsFor('2026-12-05', cfg({ lastBookingBeforeCloseMinutes: 600 }), TZ)).toEqual([]);
  });
});

describe('overlaps', () => {
  const a = at('2026-12-05T10:00:00Z');
  const b = at('2026-12-05T12:00:00Z');
  it('detects overlap and containment', () => {
    expect(overlaps(a, b, at('2026-12-05T11:00:00Z'), at('2026-12-05T13:00:00Z'))).toBe(true);
    expect(overlaps(a, b, at('2026-12-05T09:00:00Z'), at('2026-12-05T10:30:00Z'))).toBe(true);
    expect(overlaps(a, b, at('2026-12-05T10:30:00Z'), at('2026-12-05T11:00:00Z'))).toBe(true);
    expect(overlaps(a, b, at('2026-12-05T09:00:00Z'), at('2026-12-05T13:00:00Z'))).toBe(true);
  });
  it('treats touching intervals as disjoint', () => {
    expect(overlaps(a, b, b, at('2026-12-05T14:00:00Z'))).toBe(false);
    expect(overlaps(a, b, at('2026-12-05T08:00:00Z'), a)).toBe(false);
  });
  it('is false for far-apart intervals', () => {
    expect(overlaps(a, b, at('2026-12-06T10:00:00Z'), at('2026-12-06T12:00:00Z'))).toBe(false);
  });
});

describe('fitTables', () => {
  const tables = [
    { id: 'T1', seats: 2, areaId: 'in', active: true },
    { id: 'T2', seats: 4, areaId: 'in', active: true },
    { id: 'T3', seats: 4, areaId: 'roof', active: true },
    { id: 'R9', seats: 6, areaId: 'roof', active: true },
    { id: 'T8', seats: 8, areaId: 'in', active: true },
    { id: 'T9', seats: 6, areaId: 'in', active: false },
  ];
  it('picks the smallest free table that fits', () => {
    expect(fitTables(2, null, tables, new Set())).toEqual(['T1']);
    expect(fitTables(5, null, tables, new Set())).toEqual(['R9']);
  });
  it('prefers the requested area, then falls back to any area', () => {
    expect(fitTables(3, 'roof', tables, new Set())).toEqual(['T3']);
    expect(fitTables(3, 'in', tables, new Set())).toEqual(['T2']);
    expect(fitTables(7, 'roof', tables, new Set())).toEqual(['T8']);
    expect(fitTables(2, 'roof', tables, new Set(['T3', 'R9']))).toEqual(['T1']);
  });
  it('skips busy and inactive tables', () => {
    expect(fitTables(2, null, tables, new Set(['T1']))).toEqual(['T2']);
    expect(fitTables(6, 'in', tables, new Set())).toEqual(['T8']); // T9 is inactive; in-area beats a closer fit elsewhere
  });
  it('returns null when nothing fits', () => {
    expect(fitTables(9, null, tables, new Set())).toBeNull();
    expect(fitTables(6, null, tables, new Set(['R9']))).toEqual(['T8']);
    expect(fitTables(6, null, tables, new Set(['R9', 'T8']))).toBeNull();
    expect(fitTables(1, null, [], new Set())).toBeNull();
  });
});

describe('slotAvailability', () => {
  const tables = [
    { id: 'R9', seats: 6, areaId: 'roof', active: true },
    { id: 'T2', seats: 4, areaId: 'in', active: true },
  ];
  const c = cfg();
  const slot = (list: { start: Date; available: boolean }[], iso: string) => list.find((s) => s.start.toISOString() === iso)!;

  it('marks every slot available with no reservations and suggests a table', () => {
    const out = slotAvailability('2026-12-05', 6, 'roof', c, tables, [], TZ);
    expect(out).toHaveLength(13);
    expect(out.every((s) => s.available)).toBe(true);
    expect(out[0].suggestedTableIds).toEqual(['R9']);
  });

  it('blocks the slots that overlap an active booking for the whole duration window', () => {
    // R9 booked 21:30 to 23:30 IST (16:00Z to 18:00Z); duration 120 min.
    const res = [{ status: 'CONFIRMED', startAt: at('2026-12-05T16:00:00Z'), endAt: at('2026-12-05T18:00:00Z'), tableIds: ['R9'] }];
    const out = slotAvailability('2026-12-05', 6, null, c, tables, res, TZ);
    expect(slot(out, '2026-12-05T12:30:00.000Z').available).toBe(true); // 18:00 -> ends 20:00
    expect(slot(out, '2026-12-05T13:30:00.000Z').available).toBe(true); // 19:00 -> ends 21:00
    expect(slot(out, '2026-12-05T14:00:00.000Z').available).toBe(true); // 19:30 -> ends 21:30, touches
    expect(slot(out, '2026-12-05T14:30:00.000Z').available).toBe(false); // 20:00 -> ends 22:00
    expect(slot(out, '2026-12-05T16:00:00.000Z').available).toBe(false);
    expect(slot(out, '2026-12-05T17:30:00.000Z').available).toBe(false); // starts before the booking ends
    expect(slot(out, '2026-12-05T18:00:00.000Z').available).toBe(true); // starts when it ends
    expect(slot(out, '2026-12-05T14:30:00.000Z').suggestedTableIds).toEqual([]);
  });

  it('only counts UNCONFIRMED, CONFIRMED and SEATED bookings', () => {
    const mk = (status: string) => [{ status, startAt: at('2026-12-05T16:00:00Z'), endAt: at('2026-12-05T18:00:00Z'), tableIds: ['R9'] }];
    for (const s of ['UNCONFIRMED', 'CONFIRMED', 'SEATED']) {
      expect(slot(slotAvailability('2026-12-05', 6, null, c, tables, mk(s), TZ), '2026-12-05T16:00:00.000Z').available).toBe(false);
    }
    for (const s of ['COMPLETED', 'CANCELLED', 'NO_SHOW']) {
      expect(slot(slotAvailability('2026-12-05', 6, null, c, tables, mk(s), TZ), '2026-12-05T16:00:00.000Z').available).toBe(true);
    }
  });

  it('ignores bookings with no tables and falls back to another table', () => {
    const noTables = [{ status: 'CONFIRMED', startAt: at('2026-12-05T16:00:00Z'), endAt: at('2026-12-05T18:00:00Z'), tableIds: [] }];
    expect(slot(slotAvailability('2026-12-05', 6, null, c, tables, noTables, TZ), '2026-12-05T16:00:00.000Z').available).toBe(true);
    const t2 = [{ status: 'CONFIRMED', startAt: at('2026-12-05T16:00:00Z'), endAt: at('2026-12-05T18:00:00Z'), tableIds: ['T2'] }];
    const out = slotAvailability('2026-12-05', 4, null, c, tables, t2, TZ);
    expect(slot(out, '2026-12-05T16:00:00.000Z')).toMatchObject({ available: true, suggestedTableIds: ['R9'] });
  });

  it('is unavailable when no table is big enough', () => {
    const out = slotAvailability('2026-12-05', 12, null, c, tables, [], TZ);
    expect(out.every((s) => !s.available)).toBe(true);
  });
});

describe('depositFor', () => {
  it('is 0 below the threshold and per person from it', () => {
    expect(depositFor(5, cfg())).toBe(0);
    expect(depositFor(6, cfg())).toBe(1500);
    expect(depositFor(8, cfg({ depositPerPerson: 100.5 }))).toBe(804);
  });
  it('is 0 when deposits are off', () => {
    expect(depositFor(20, cfg({ depositFromParty: 0 }))).toBe(0);
  });
});

describe('parseReservationReply', () => {
  it('recognises confirmations, case and spacing insensitive', () => {
    for (const t of ['CONFIRM', 'confirm', ' Yes ', 'y', 'Ok', 'o k'.replace(' ', '')]) {
      expect(parseReservationReply(t)).toBe('CONFIRM');
    }
  });
  it('shares CANCEL and STATUS words with the queue', () => {
    expect(parseReservationReply('cancel')).toBe('CANCEL');
    expect(parseReservationReply('STOP')).toBe('CANCEL');
    expect(parseReservationReply('status')).toBe('STATUS');
    expect(parseReservationReply('where')).toBe('STATUS');
    expect(parseReservationReply('?')).toBe('STATUS');
  });
  it('treats everything else as unknown (including the queue-only LATE)', () => {
    expect(parseReservationReply('late')).toBe('UNKNOWN');
    expect(parseReservationReply('hello')).toBe('UNKNOWN');
    expect(parseReservationReply('')).toBe('UNKNOWN');
    expect(parseReservationReply(undefined as any)).toBe('UNKNOWN');
  });
});
