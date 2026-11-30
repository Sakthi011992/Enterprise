import { TenantContext } from '../../common/tenancy/tenant-context';
import { hashToken } from '../auth/token.util';
import { ReservationHooks } from './reservation-hooks';
import { ReservationRateLimiter } from './reservation-rate-limiter';
import { ReservationsPublicService } from './reservations-public.service';
import { ReservationsService } from './reservations.service';
import { at, cfg, codeOf, fakeOrdersRepo, FakeReservationsRepo, NOW, reservation } from './reservations-test-kit';

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

function setup(config = cfg()) {
  const repo = new FakeReservationsRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const messaging: any = { enqueueReservation: jest.fn(async () => undefined) };
  const realtime: any = { publish: jest.fn() };
  const svc = new ReservationsService(repo as any, configSvc, messaging, fakeOrdersRepo(repo) as any, realtime, new ReservationHooks(), undefined, undefined);
  const limiter = new ReservationRateLimiter();
  const pub = new ReservationsPublicService(repo as any, configSvc, svc, limiter);
  return { pub, repo, messaging, limiter };
}

const body = (over: any = {}) => ({
  guestName: 'Deepa Nair', phone: '9123456789', partySize: 4, startAt: at('20:00').toISOString(), areaId: 'a-in', whatsappConsent: true, ...over,
});

describe('ReservationsPublicService.info', () => {
  it('shows outlet info, areas and slots without table names; past slots are not offered', async () => {
    const { pub } = setup();
    const r: any = await pub.info('PB01', { date: '2026-12-05', partySize: 4 }, '1.1.1.1');
    expect(r).toMatchObject({
      outletName: 'Pegs & Bottles', onlineBooking: true, freeCancelHoursBefore: 4, maxPartyOnline: 10, maxDaysAhead: 30, depositRequired: 0,
      areas: [{ id: 'a-roof', name: 'Rooftop' }, { id: 'a-in', name: 'Indoor' }],
    });
    expect(r.slots).toHaveLength(13);
    expect(Object.keys(r.slots[0]).sort()).toEqual(['available', 'start']);
    const by = (hhmm: string) => r.slots.find((s: any) => s.start === at(hhmm).toISOString());
    expect(by('19:00').available).toBe(false); // not after now
    expect(by('19:30').available).toBe(true);
  });

  it('strikes out slots with no table, and a date beyond maxDaysAhead is all unavailable', async () => {
    const s = setup();
    s.repo.reservations = ['r7', 'r8', 'r9', 'i1'].map((t) => reservation({ tableIds: [t], startAt: at('21:30') }));
    const r: any = await s.pub.info('PB01', { date: '2026-12-05', partySize: 4 }, 'ip');
    expect(r.slots.find((x: any) => x.start === at('21:30').toISOString()).available).toBe(false);
    const far: any = await s.pub.info('PB01', { date: '2027-02-01', partySize: 2 }, 'ip');
    expect(far.slots.every((x: any) => !x.available)).toBe(true);
  });

  it('tells the page when online booking is off, with no slots', async () => {
    const { pub } = setup(cfg({ onlineBooking: false }));
    expect(await pub.info('PB01', {}, 'ip')).toMatchObject({ onlineBooking: false, slots: [], outletName: 'Pegs & Bottles' });
  });

  it('PARTY_TOO_LARGE above maxPartyOnline, 404 for an unknown outlet, deposit shown for a big party', async () => {
    const { pub } = setup();
    expect(await codeOf(pub.info('PB01', { partySize: 11 }, 'ip'))).toMatchObject({ status: 400, code: 'PARTY_TOO_LARGE' });
    expect(await codeOf(pub.info('NOPE', {}, 'ip'))).toMatchObject({ status: 404, code: 'OUTLET_NOT_FOUND' });
    expect(((await pub.info('PB01', { partySize: 8 }, 'ip')) as any).depositRequired).toBe(2000);
  });

  it('sets the tenant context from the outlet code', async () => {
    const { pub } = setup();
    await TenantContext.run({}, async () => {
      await pub.info('PB01', {}, 'ip');
      expect(TenantContext.get()).toMatchObject({ tenantId: 't1', outletId: 'o1' });
    });
  });
});

describe('ReservationsPublicService.book', () => {
  it('creates an UNCONFIRMED online booking with a table, no message yet, and answers the token', async () => {
    const { pub, repo, messaging } = setup();
    const r = await pub.book('PB01', body(), '1.1.1.1');
    expect(r).toEqual({ publicToken: expect.stringMatching(/^[0-9a-f]{32}$/), status: 'UNCONFIRMED', startAt: at('20:00').toISOString(), depositRequired: 0 });
    expect(repo.reservations[0]).toMatchObject({
      source: 'ONLINE', status: 'UNCONFIRMED', whatsappConsent: true, phoneE164: '+919123456789', phoneHash: hashToken('+919123456789'),
      createdById: null, tenantId: 't1', outletId: 'o1', depositStatus: 'NONE',
    });
    expect(repo.reservations[0].tables).toEqual([{ tableId: 'i1' }]);
    expect(messaging.enqueueReservation).not.toHaveBeenCalled();
  });

  it('a party that needs a deposit gets REQUIRED ("payable at the venue"), not a payment', async () => {
    const { pub, repo } = setup();
    const r = await pub.book('PB01', body({ partySize: 6, areaId: 'a-roof' }), 'ip');
    expect(r.depositRequired).toBe(1500);
    expect(repo.reservations[0]).toMatchObject({ depositStatus: 'REQUIRED', depositMethod: null });
  });

  it('refuses when online booking is off (403) or reservations are disabled', async () => {
    expect(await codeOf(setup(cfg({ onlineBooking: false })).pub.book('PB01', body(), 'ip'))).toMatchObject({ status: 403, code: 'ONLINE_BOOKING_OFF' });
    expect(await codeOf(setup(cfg({ enabled: false })).pub.book('PB01', body(), 'ip'))).toMatchObject({ code: 'ONLINE_BOOKING_OFF' });
  });

  it('validates name, phone, consent and party size', async () => {
    const { pub, repo } = setup();
    expect(await codeOf(pub.book('PB01', body({ guestName: '' }), 'ip'))).toMatchObject({ code: 'GUEST_NAME_REQUIRED' });
    expect(await codeOf(pub.book('PB01', body({ phone: undefined }), 'ip'))).toMatchObject({ status: 400, code: 'PHONE_INVALID' });
    expect(await codeOf(pub.book('PB01', body({ phone: '123' }), 'ip'))).toMatchObject({ code: 'PHONE_INVALID' });
    expect(await codeOf(pub.book('PB01', body({ whatsappConsent: false }), 'ip'))).toMatchObject({ status: 400, code: 'CONSENT_REQUIRED' });
    expect(await codeOf(pub.book('PB01', body({ partySize: 11 }), 'ip'))).toMatchObject({ status: 400, code: 'PARTY_TOO_LARGE' });
    expect(await codeOf(pub.book('PB01', body({ partySize: 0 }), 'ip'))).toMatchObject({ code: 'PARTY_SIZE_INVALID' });
    expect(repo.reservations).toHaveLength(0);
  });

  it('SLOT_UNAVAILABLE for the past, off the slot grid or outside opening hours', async () => {
    const { pub } = setup();
    expect(await codeOf(pub.book('PB01', body({ startAt: at('18:30').toISOString() }), 'ip'))).toMatchObject({ status: 409, code: 'SLOT_UNAVAILABLE' });
    expect(await codeOf(pub.book('PB01', body({ startAt: at('20:15').toISOString() }), 'ip'))).toMatchObject({ code: 'SLOT_UNAVAILABLE' });
    expect(await codeOf(pub.book('PB01', body({ startAt: at('10:00', '2026-12-06').toISOString() }), 'ip'))).toMatchObject({ code: 'SLOT_UNAVAILABLE' });
  });

  it('SLOT_UNAVAILABLE when the last table is taken between the page load and the booking', async () => {
    const s = setup();
    s.repo.reservations = ['r7', 'r8', 'r9', 'i1'].map((t) => reservation({ tableIds: [t], startAt: at('20:00') }));
    expect(await codeOf(s.pub.book('PB01', body(), 'ip'))).toMatchObject({ status: 409, code: 'SLOT_UNAVAILABLE' });
    expect(s.repo.reservations).toHaveLength(4);
  });

  it('TOO_FAR_AHEAD beyond maxDaysAhead', async () => {
    const { pub } = setup();
    expect(await codeOf(pub.book('PB01', body({ startAt: at('20:00', '2027-01-05').toISOString() }), 'ip'))).toMatchObject({ status: 400, code: 'TOO_FAR_AHEAD' });
    await expect(pub.book('PB01', body({ startAt: at('20:00', '2027-01-04').toISOString() }), 'ip')).resolves.toBeDefined();
  });

  it('allows at most 2 active online bookings per phone', async () => {
    const { pub, repo } = setup();
    await pub.book('PB01', body(), 'ip');
    await pub.book('PB01', body({ startAt: at('20:00', '2026-12-06').toISOString() }), 'ip');
    expect(await codeOf(pub.book('PB01', body({ startAt: at('20:00', '2026-12-07').toISOString() }), 'ip'))).toMatchObject({ status: 409, code: 'TOO_MANY_BOOKINGS' });
    expect(repo.reservations).toHaveLength(2);
    // Another number is fine, and a cancelled booking frees the slot.
    await expect(pub.book('PB01', body({ phone: '9234567890' }), 'ip')).resolves.toBeDefined();
    repo.reservations[0].status = 'CANCELLED';
    await expect(pub.book('PB01', body({ startAt: at('20:00', '2026-12-07').toISOString() }), 'ip')).resolves.toBeDefined();
  });

  it('rate limits per IP (10 per minute) and per phone (3 per hour)', async () => {
    const a = setup();
    for (let i = 0; i < 10; i++) await codeOf(a.pub.book('PB01', body({ guestName: '' }), '9.9.9.9')); // each counts, each fails validation
    expect(await codeOf(a.pub.book('PB01', body(), '9.9.9.9'))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    const b = setup();
    const phone = '9345678901';
    for (const d of ['06', '07']) await b.pub.book('PB01', body({ phone, startAt: at('20:00', `2026-12-${d}`).toISOString() }), `ip-${d}`);
    // Two active bookings already stop a third; free one so the per-phone window is what trips.
    b.repo.reservations.forEach((r) => (r.status = 'CANCELLED'));
    await b.pub.book('PB01', body({ phone, startAt: at('21:00', '2026-12-08').toISOString() }), 'ip-x');
    b.repo.reservations.forEach((r) => (r.status = 'CANCELLED'));
    expect(await codeOf(b.pub.book('PB01', body({ phone, startAt: at('21:30', '2026-12-08').toISOString() }), 'ip-y'))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
  });
});

describe('ReservationsPublicService.status / cancel', () => {
  it('shows the booking without any phone, with a short name, and sets the tenant context', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', publicToken: 'tok', guestName: 'Deepa Nair', status: 'UNCONFIRMED', areaId: 'a-in', partySize: 4 })];
    await TenantContext.run({}, async () => {
      const r: any = await s.pub.status('tok', 'ip');
      expect(r).toMatchObject({
        outletName: 'Pegs & Bottles', guestName: 'Deepa N.', partySize: 4, status: 'UNCONFIRMED', timeLabel: '21:30', area: { id: 'a-in', name: 'Indoor' },
        freeCancelHoursBefore: 4, canCancel: true,
      });
      expect(JSON.stringify(r)).not.toContain('9800000030');
      expect(TenantContext.get()).toMatchObject({ tenantId: 't1', outletId: 'o1' });
    });
    expect(await codeOf(s.pub.status('missing', 'ip'))).toMatchObject({ status: 404, code: 'RESERVATION_NOT_FOUND' });
  });

  it('cancel: the guest leaves, RES_CANCELLED is queued, a second cancel is fine, a seated one is refused', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'a', publicToken: 'tok-a', status: 'CONFIRMED', depositStatus: 'PAID', depositAmount: 1500 as any }),
      reservation({ id: 'b', publicToken: 'tok-b', status: 'SEATED' }),
    ];
    const r: any = await s.pub.cancel('tok-a', 'ip');
    expect(r.status).toBe('CANCELLED');
    expect(s.repo.reservations[0]).toMatchObject({ closedReason: 'cancelled_by_guest', depositStatus: 'PAID' });
    expect(s.messaging.enqueueReservation.mock.calls.map((c: any[]) => c[2])).toEqual(['RES_CANCELLED']);
    expect(((await s.pub.cancel('tok-a', 'ip')) as any).status).toBe('CANCELLED');
    expect(s.messaging.enqueueReservation).toHaveBeenCalledTimes(1);
    expect(await codeOf(s.pub.cancel('tok-b', 'ip'))).toMatchObject({ status: 409, code: 'RESERVATION_BAD_STATUS' });
  });
});
