import { DEFAULT_RESERVATION_CONFIG } from '../reservation-config/reservation-config.types';
import { addDays, businessDayWindow, isOnSlotGrid, localDate, serviceDayOf } from './reservation-time';
import { dateLabel, reservationStatusUrl, reservationVars, timeLabel } from './reservation-vars';
import { toReservationView } from './reservation-view';
import { at, reservation } from './reservations-test-kit';

const TZ = 'Asia/Kolkata';
const cfg = () => JSON.parse(JSON.stringify(DEFAULT_RESERVATION_CONFIG));

describe('reservation-time', () => {
  it('addDays crosses months and years', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
    expect(addDays('2026-03-01', -1)).toBe('2026-02-28');
  });

  it('localDate is the calendar date in the outlet zone', () => {
    expect(localDate(new Date('2026-12-05T19:00:00Z'), TZ)).toBe('2026-12-06'); // 00:30 IST
    expect(localDate(at('21:00'), TZ)).toBe('2026-12-05');
  });

  it('serviceDayOf: an evening belongs to the day it opened, also after midnight', () => {
    expect(serviceDayOf(at('18:00'), cfg(), TZ)).toBe('2026-12-05');
    expect(serviceDayOf(at('00:00', '2026-12-06'), cfg(), TZ)).toBe('2026-12-05');
    expect(serviceDayOf(at('00:30', '2026-12-06'), cfg(), TZ)).toBeNull(); // last booking is 60 min before 01:00 close
    expect(serviceDayOf(at('17:59'), cfg(), TZ)).toBeNull();
    expect(serviceDayOf(at('12:00'), cfg(), TZ)).toBeNull();
  });

  it('serviceDayOf is null on a day without opening hours', () => {
    const c = cfg();
    c.openingHours = c.openingHours.filter((h: any) => h.day !== 6); // Saturday closed
    expect(serviceDayOf(at('20:00'), c, TZ)).toBeNull();
  });

  it('isOnSlotGrid only for exact slot starts', () => {
    expect(isOnSlotGrid(at('20:00'), cfg(), TZ)).toBe(true);
    expect(isOnSlotGrid(at('20:15'), cfg(), TZ)).toBe(false);
    expect(isOnSlotGrid(at('10:00'), cfg(), TZ)).toBe(false);
  });

  it('businessDayWindow runs 05:00 to 05:00 local', () => {
    const w = businessDayWindow('2026-12-05', TZ);
    expect(w.from).toEqual(at('05:00'));
    expect(w.to).toEqual(at('05:00', '2026-12-06'));
  });
});

describe('reservation-vars', () => {
  it('labels date and 24 h time in the outlet zone', () => {
    expect(timeLabel(at('21:30'), TZ)).toBe('21:30');
    expect(timeLabel(at('00:00', '2026-12-06'), TZ)).toBe('00:00');
    expect(dateLabel(at('21:30'), TZ)).toMatch(/Sat/);
    expect(dateLabel(at('21:30'), TZ)).toMatch(/Dec/);
  });

  it('statusUrl uses GUEST_APP_BASE_URL', () => {
    const old = process.env.GUEST_APP_BASE_URL;
    process.env.GUEST_APP_BASE_URL = 'https://app.example.com/';
    expect(reservationStatusUrl('abc')).toBe('https://app.example.com/#/book/s/abc');
    if (old === undefined) delete process.env.GUEST_APP_BASE_URL;
    else process.env.GUEST_APP_BASE_URL = old;
  });

  it('reservationVars fills every template variable; deposit only while REQUIRED or PAID', () => {
    const r = reservation({ depositStatus: 'PAID', depositAmount: 1500 as any });
    expect(reservationVars(r, 'Pegs & Bottles', TZ)).toMatchObject({
      name: 'Arjun N', party: '6', outlet: 'Pegs & Bottles', time: '21:30', deposit: '₹1,500',
    });
    expect(reservationVars(reservation({ depositStatus: 'APPLIED', depositAmount: 1500 as any }), 'x', TZ).deposit).toBe('');
    expect(reservationVars(reservation(), 'x', TZ).deposit).toBe('');
  });
});

describe('toReservationView', () => {
  const ctx = (over: any = {}) => ({
    now: at('21:00'), area: { id: 'a-roof', name: 'Rooftop' }, tables: [{ id: 'r9', name: 'R9', seats: 6 }, { id: 'r8', name: 'R8', seats: 6 }],
    lastMessage: { kind: 'RES_CONFIRMED', status: 'DELIVERED' }, requiredDeposit: 1500, holdMinutes: 15, ...over,
  });

  it('builds the PLAN 2.5 shape: masked phone, only its own tables, deposit strings', () => {
    const v = toReservationView(
      reservation({ depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI', customer: { id: 'c1', name: 'Arjun N', tierKey: 'MEMBER' } }),
      ctx(),
    );
    expect(v).toMatchObject({
      guestName: 'Arjun N', partySize: 6, status: 'CONFIRMED', source: 'HOST', needsTables: false, holdOver: false, lastReply: null,
      tables: [{ id: 'r9', name: 'R9', seats: 6 }], area: { id: 'a-roof', name: 'Rooftop' },
      deposit: { status: 'PAID', amount: '1500.00', method: 'UPI', required: '1500.00' },
      customer: { id: 'c1', name: 'Arjun N', tier: 'MEMBER' }, lastMessage: { kind: 'RES_CONFIRMED', status: 'DELIVERED' },
    });
    expect(v.phoneMasked).not.toContain('9800000030');
    expect(v.phoneMasked?.startsWith('98')).toBe(true);
    expect(v.phoneMasked?.endsWith('30')).toBe(true);
  });

  it('holdOver once now passes startAt + hold; needsTables for an open booking without tables; no phone, no customer', () => {
    const late = toReservationView(reservation({ phoneE164: null, tableIds: [] }), ctx({ now: at('21:46') }));
    expect(late).toMatchObject({ holdOver: true, needsTables: true, phoneMasked: null, customer: null, tables: [] });
    expect(toReservationView(reservation(), ctx({ now: at('21:45') })).holdOver).toBe(true);
    expect(toReservationView(reservation(), ctx({ now: at('21:44') })).holdOver).toBe(false);
    expect(toReservationView(reservation({ status: 'NO_SHOW', tableIds: [] }), ctx({ now: at('23:00') }))).toMatchObject({ holdOver: false, needsTables: false });
  });
});
