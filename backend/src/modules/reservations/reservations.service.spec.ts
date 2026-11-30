import { ReservationHooks } from './reservation-hooks';
import { ReservationsService } from './reservations.service';
import { at, auth, cfg, codeOf, fakeOrdersRepo, FakeReservationsRepo, min, NOW, reservation } from './reservations-test-kit';

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

function setup(config = cfg(), withCrm = true) {
  const repo = new FakeReservationsRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const messaging: any = { enqueueReservation: jest.fn(async () => undefined) };
  const realtime: any = { publish: jest.fn() };
  const hooks = new ReservationHooks();
  const crm: any = { findOrCreateByPhone: jest.fn(async () => ({ id: 'c1' })) };
  const queueHooks: any = { tableFreed: jest.fn() };
  const svc = new ReservationsService(repo as any, configSvc, messaging, fakeOrdersRepo(repo) as any, realtime, hooks, withCrm ? crm : undefined, queueHooks);
  svc.onModuleInit();
  return { svc, repo, messaging, realtime, hooks, crm, queueHooks };
}

const body = (over: any = {}) => ({
  guestName: 'Arjun N', phone: '98000 00030', partySize: 6, startAt: at('21:30').toISOString(), areaId: 'a-roof', whatsappConsent: true, ...over,
});
const kinds = (s: ReturnType<typeof setup>) => s.messaging.enqueueReservation.mock.calls.map((c: any[]) => c[2]);

describe('ReservationsService.create', () => {
  it('assigns the single best-fit free table (R9 when R7 and R8 are booked), CONFIRMED by default', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'b7', tableIds: ['r7'], startAt: at('20:30') }),
      reservation({ id: 'b8', tableIds: ['r8'], startAt: at('21:00') }),
    ];
    const v = await s.svc.create(body(), auth);
    expect(v.tables.map((t) => t.name)).toEqual(['R9']);
    expect(v).toMatchObject({ status: 'CONFIRMED', source: 'HOST', guestName: 'Arjun N', needsTables: false, whatsappConsent: true });
    expect(v.endAt).toBe(at('23:30').toISOString());
    expect(s.repo.reservations).toHaveLength(3);
  });

  it('requires a deposit from party 6 (REQUIRED 1500) and takes a recorded deposit as PAID', async () => {
    const a = setup();
    const v1 = await a.svc.create(body(), auth);
    expect(v1.deposit).toEqual({ status: 'REQUIRED', amount: '1500.00', method: null, required: '1500.00' });
    const b = setup();
    const v2 = await b.svc.create(body({ deposit: { amount: 1500, method: 'UPI', reference: 'UTR1' } }), auth);
    expect(v2.deposit).toEqual({ status: 'PAID', amount: '1500.00', method: 'UPI', required: '1500.00' });
    const c = setup();
    const v3 = await c.svc.create(body({ partySize: 4 }), auth);
    expect(v3.deposit).toEqual({ status: 'NONE', amount: null, method: null, required: '0.00' });
  });

  it('queues RES_CONFIRMED for a confirmed booking with date and time variables, none for UNCONFIRMED', async () => {
    const a = setup();
    await a.svc.create(body(), auth);
    expect(kinds(a)).toEqual(['RES_CONFIRMED']);
    const vars = a.messaging.enqueueReservation.mock.calls[0][3];
    expect(vars).toMatchObject({ name: 'Arjun N', time: '21:30', party: '6', outlet: 'Pegs & Bottles', deposit: '₹1,500' });
    expect(vars.date).toContain('Sat');
    expect(vars.statusUrl).toMatch(/\/book\/s\/[0-9a-f]{32}$/);
    const b = setup();
    await b.svc.create(body({ status: 'UNCONFIRMED' }), auth);
    expect(b.messaging.enqueueReservation).not.toHaveBeenCalled();
  });

  it('keeps the phone but sends nothing without WhatsApp consent', async () => {
    const s = setup();
    const v = await s.svc.create(body({ whatsappConsent: false }), auth);
    expect(v.whatsappConsent).toBe(false);
    expect(v.phoneMasked).not.toBeNull();
    expect(s.messaging.enqueueReservation).not.toHaveBeenCalled();
  });

  it('locks the tables before the overlap check and the insert (double-booking guard)', async () => {
    const s = setup();
    await s.svc.create(body({ tableIds: ['r8', 'r7'] }), auth);
    expect(s.repo.log).toEqual(['lock:r7,r8', 'insert']);
    const auto = setup();
    await auto.svc.create(body(), auth);
    expect(auto.repo.log[0]).toBe('lock:i1,i2,r7,r8,r9');
    expect(auto.repo.log.indexOf('lock:i1,i2,r7,r8,r9')).toBeLessThan(auto.repo.log.indexOf('insert'));
  });

  it('TABLE_CONFLICT (409, table ids) when an explicit table is booked in that window', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ tableIds: ['r7'], startAt: at('22:30') })];
    const r = await codeOf(s.svc.create(body({ tableIds: ['r7', 'r8'] }), auth));
    expect(r).toMatchObject({ status: 409, code: 'TABLE_CONFLICT', details: { tableIds: ['r7'] } });
    expect(s.repo.reservations).toHaveLength(1);
  });

  it('a back-to-back booking on the same table is not a conflict (half-open intervals)', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ tableIds: ['r7'], startAt: at('19:30') })]; // ends 21:30
    await expect(s.svc.create(body({ tableIds: ['r7'] }), auth)).resolves.toBeDefined();
  });

  it('TABLE_NOT_FOUND (404) for an unknown table id', async () => {
    const s = setup();
    expect(await codeOf(s.svc.create(body({ tableIds: ['nope'] }), auth))).toMatchObject({ status: 404, code: 'TABLE_NOT_FOUND' });
  });

  it('with no fitting table a host booking is still created and flagged "needs tables"', async () => {
    const s = setup();
    const v = await s.svc.create(body({ partySize: 12, areaId: null }), auth);
    expect(v.tables).toEqual([]);
    expect(v.needsTables).toBe(true);
    expect(s.repo.reservations).toHaveLength(1);
  });

  it('SLOT_CLOSED outside opening hours, but a slot after midnight of the same evening is fine', async () => {
    const s = setup();
    expect(await codeOf(s.svc.create(body({ startAt: at('10:00').toISOString() }), auth))).toMatchObject({ status: 409, code: 'SLOT_CLOSED' });
    expect(await codeOf(s.svc.create(body({ startAt: at('00:30', '2026-12-06').toISOString() }), auth))).toMatchObject({ code: 'SLOT_CLOSED' });
    await expect(s.svc.create(body({ startAt: at('00:00', '2026-12-06').toISOString(), tableIds: ['r8'] }), auth)).resolves.toBeDefined();
    // Hosts may book off the 30-minute grid inside the hours.
    await expect(s.svc.create(body({ startAt: at('20:45').toISOString(), tableIds: ['r7'] }), auth)).resolves.toBeDefined();
  });

  it('validates party size, phone and name', async () => {
    const s = setup();
    expect(await codeOf(s.svc.create(body({ partySize: 0 }), auth))).toMatchObject({ status: 400, code: 'PARTY_SIZE_INVALID' });
    expect(await codeOf(s.svc.create(body({ partySize: 51 }), auth))).toMatchObject({ code: 'PARTY_SIZE_INVALID' });
    expect(await codeOf(s.svc.create(body({ phone: '12ab' }), auth))).toMatchObject({ status: 400, code: 'PHONE_INVALID' });
    expect(await codeOf(s.svc.create(body({ guestName: '  ' }), auth))).toMatchObject({ code: 'GUEST_NAME_REQUIRED' });
    expect(await codeOf(s.svc.create(body({ areaId: 'zz' }), auth))).toMatchObject({ status: 404, code: 'AREA_NOT_FOUND' });
    expect(s.repo.reservations).toHaveLength(0);
  });

  it('links a customer profile by phone (source RESERVATION) and not without a phone', async () => {
    const s = setup();
    await s.svc.create(body(), auth);
    expect(s.crm.findOrCreateByPhone).toHaveBeenCalledWith(expect.anything(), { tenantId: 't1', name: 'Arjun N', phoneE164: '+919800000030', source: 'RESERVATION' });
    expect(s.repo.reservations[0].customerId).toBe('c1');
    const n = setup();
    await n.svc.create(body({ phone: null, whatsappConsent: true }), auth);
    expect(n.crm.findOrCreateByPhone).not.toHaveBeenCalled();
    expect(n.messaging.enqueueReservation).not.toHaveBeenCalled();
  });

  it('works without CrmHooks (optional)', async () => {
    const s = setup(cfg(), false);
    await s.svc.create(body(), auth);
    expect(s.repo.reservations[0].customerId).toBeNull();
  });

  it('403 when reservations are turned off', async () => {
    const s = setup(cfg({ enabled: false }));
    expect(await codeOf(s.svc.create(body(), auth))).toMatchObject({ status: 403, code: 'RESERVATIONS_DISABLED' });
  });

  it('publishes reservation.updated after the insert', async () => {
    const s = setup();
    await s.svc.create(body(), auth);
    expect(s.realtime.publish).toHaveBeenCalledWith([expect.objectContaining({ scope: 'outlet', event: 'reservation.updated', payload: { reservationId: 'new1', status: 'CONFIRMED' } })]);
  });
});

describe('ReservationsService.availability', () => {
  it('lists slots up to the last booking time, including one after midnight, with the suggested table', async () => {
    const s = setup();
    const r = await s.svc.availability({ date: '2026-12-05', partySize: 6, areaId: 'a-roof' }, auth);
    expect(r.slots).toHaveLength(13); // 18:00 .. 00:00 every 30 min
    expect(r.slots[0].start).toBe(at('18:00').toISOString());
    expect(r.slots[12].start).toBe(at('00:00', '2026-12-06').toISOString());
    expect(r.slots.every((x) => x.available)).toBe(true);
    expect(r.slots[0].suggestedTables).toEqual([{ id: 'r7', name: 'R7', seats: 6 }]);
    expect(r.depositRequired).toBe(1500);
  });

  it('marks a slot unavailable when every table that fits is booked in its window', async () => {
    const s = setup();
    s.repo.reservations = ['r7', 'r8', 'r9'].map((t) => reservation({ tableIds: [t], startAt: at('21:30') }));
    const r = await s.svc.availability({ date: '2026-12-05', partySize: 6 }, auth);
    const by = (hhmm: string) => r.slots.find((x) => x.start === at(hhmm).toISOString())!;
    expect(by('19:30').available).toBe(true); // ends 21:30, touching
    expect(by('20:00').available).toBe(false);
    expect(by('23:00').available).toBe(false);
    expect(by('23:30').available).toBe(true);
    expect(by('20:00').suggestedTables).toEqual([]);
    // A smaller party still fits a 4-seat indoor table.
    const small = await s.svc.availability({ date: '2026-12-05', partySize: 3 }, auth);
    expect(small.slots.find((x) => x.start === at('21:30').toISOString())).toMatchObject({ available: true, suggestedTables: [{ id: 'i1', name: 'I1', seats: 4 }] });
  });

  it('rejects a bad date or party size', async () => {
    const s = setup();
    expect(await codeOf(s.svc.availability({ date: '5/12' }, auth))).toMatchObject({ status: 400, code: 'DATE_INVALID' });
    expect(await codeOf(s.svc.availability({ partySize: 0 }, auth))).toMatchObject({ code: 'PARTY_SIZE_INVALID' });
  });
});

describe('ReservationsService.list', () => {
  it('returns the business day in start order, filtered by status', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'late', startAt: at('22:00') }),
      reservation({ id: 'early', startAt: at('20:00'), status: 'UNCONFIRMED' }),
      reservation({ id: 'other-day', startAt: at('20:00', '2026-12-07') }),
      reservation({ id: 'after-midnight', startAt: at('00:00', '2026-12-06') }),
    ];
    const all = await s.svc.list({}, auth);
    expect(all.data.map((x) => x.id)).toEqual(['early', 'late', 'after-midnight']);
    const filtered = await s.svc.list({ date: '2026-12-05', status: 'unconfirmed' }, auth);
    expect(filtered.data.map((x) => x.id)).toEqual(['early']);
    const range = await s.svc.list({ from: '2026-12-05', to: '2026-12-07' }, auth);
    expect(range.data.map((x) => x.id)).toContain('other-day');
  });

  it('marks holdOver once the hold time has passed', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ startAt: min(NOW, -20) })];
    expect((await s.svc.list({}, auth)).data[0].holdOver).toBe(true);
  });
});

describe('ReservationsService.update', () => {
  it('re-checks conflicts when the time changes (TABLE_CONFLICT) and ignores the booking itself', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'me', tableIds: ['r9'], startAt: at('21:30') }), reservation({ id: 'x', tableIds: ['r9'], startAt: at('23:30') })];
    expect(await codeOf(s.svc.update('me', { startAt: at('22:30').toISOString() }, auth))).toMatchObject({ status: 409, code: 'TABLE_CONFLICT' });
    // Moving within its own window does not clash with itself.
    await expect(s.svc.update('me', { startAt: at('21:00').toISOString() }, auth)).resolves.toMatchObject({ id: 'me' });
    expect(s.repo.log[0]).toMatch(/^lock:r9/);
  });

  it('a party change recomputes the required deposit and a time change resets reminder flags', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'me', partySize: 4, reminderSentAt: NOW, holdAlertedAt: NOW })];
    const v = await s.svc.update('me', { partySize: 6, startAt: at('22:00').toISOString() }, auth);
    expect(v.deposit).toMatchObject({ status: 'REQUIRED', amount: '1500.00' });
    expect(s.repo.reservations[0]).toMatchObject({ reminderSentAt: null, holdAlertedAt: null, endAt: at('00:00', '2026-12-06') });
  });

  it('a phone change re-links the customer and clears consent when the phone is removed', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'me' })];
    await s.svc.update('me', { phone: '9811111111' }, auth);
    expect(s.crm.findOrCreateByPhone).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ phoneE164: '+919811111111' }));
    await s.svc.update('me', { phone: '' }, auth);
    expect(s.repo.reservations[0]).toMatchObject({ phoneE164: null, phoneHash: null, whatsappConsent: false });
  });

  it('RESERVATION_CLOSED (409) for a closed booking and 404 for an unknown one', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'done', status: 'COMPLETED' })];
    expect(await codeOf(s.svc.update('done', { notes: 'x' }, auth))).toMatchObject({ status: 409, code: 'RESERVATION_CLOSED' });
    expect(await codeOf(s.svc.update('zz', {}, auth))).toMatchObject({ status: 404, code: 'RESERVATION_NOT_FOUND' });
  });

  it('confirming through PATCH sends RES_CONFIRMED', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'me', status: 'UNCONFIRMED' })];
    await s.svc.update('me', { status: 'CONFIRMED' }, auth);
    expect(kinds(s)).toEqual(['RES_CONFIRMED']);
  });
});

describe('status transitions', () => {
  it('confirm: UNCONFIRMED to CONFIRMED with RES_CONFIRMED, once; not from any other status', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'u', status: 'UNCONFIRMED', confirmedAt: null })];
    const v = await s.svc.confirm('u', auth);
    expect(v.status).toBe('CONFIRMED');
    expect(s.repo.reservations[0].confirmedAt).toEqual(NOW);
    expect(kinds(s)).toEqual(['RES_CONFIRMED']);
    expect(await codeOf(s.svc.confirm('u', auth))).toMatchObject({ status: 409, code: 'RESERVATION_BAD_STATUS' });
  });

  it('confirm skips RES_CONFIRMED when a confirmation or CONFIRM ack already went out', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'u', status: 'UNCONFIRMED' })];
    s.repo.messages = [{ reservationId: 'u', kind: 'RES_CONFIRM_ACK' }];
    await s.svc.confirm('u', auth);
    expect(s.messaging.enqueueReservation).not.toHaveBeenCalled();
  });

  it('complete: SEATED only', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', status: 'SEATED' }), reservation({ id: 'b' })];
    expect((await s.svc.complete('a', auth)).status).toBe('COMPLETED');
    expect(await codeOf(s.svc.complete('b', auth))).toMatchObject({ code: 'RESERVATION_BAD_STATUS' });
  });

  it('cancel: RES_CANCELLED, closedReason, a PAID deposit stays PAID unless the host decides', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI' }),
      reservation({ id: 'b', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI' }),
    ];
    const a = await s.svc.cancel('a', {}, auth);
    expect(a.status).toBe('CANCELLED');
    expect(a.deposit.status).toBe('PAID');
    expect(s.repo.reservations[0]).toMatchObject({ closedReason: 'cancelled_by_host', closedAt: NOW });
    const b = await s.svc.cancel('b', { reason: 'guest called', deposit: 'REFUNDED' }, auth);
    expect(b.deposit.status).toBe('REFUNDED');
    expect(kinds(s)).toEqual(['RES_CANCELLED', 'RES_CANCELLED']);
    expect(await codeOf(s.svc.cancel('a', {}, auth))).toMatchObject({ status: 409, code: 'RESERVATION_BAD_STATUS' });
  });

  it('cancel: a SEATED booking cannot be cancelled (active = unconfirmed or confirmed)', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', status: 'SEATED' })];
    expect(await codeOf(s.svc.cancel('a', {}, auth))).toMatchObject({ code: 'RESERVATION_BAD_STATUS' });
  });

  it('no-show: a PAID deposit is forfeited by default, refunded on request, RES_NO_SHOW queued', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1500 as any }),
      reservation({ id: 'b', depositStatus: 'PAID', depositAmount: 1500 as any }),
      reservation({ id: 'c', depositStatus: 'REQUIRED', depositAmount: 1500 as any }),
    ];
    expect((await s.svc.noShow('a', {}, auth)).deposit.status).toBe('FORFEITED');
    expect((await s.svc.noShow('b', { deposit: 'REFUNDED' }, auth)).deposit.status).toBe('REFUNDED');
    expect((await s.svc.noShow('c', {}, auth)).deposit.status).toBe('REQUIRED');
    expect(kinds(s)).toEqual(['RES_NO_SHOW', 'RES_NO_SHOW', 'RES_NO_SHOW']);
    expect(s.repo.reservations[0]).toMatchObject({ status: 'NO_SHOW', closedReason: 'no_show' });
  });

  describe('table release on cancel / no-show', () => {
    const inWindow = () => at('19:15'); // now is 19:00, the reserve window (30 min) has begun

    it('frees a RESERVED table this booking held and tells the walk-in queue', async () => {
      const s = setup();
      s.repo.tables.find((t) => t.id === 'r9')!.status = 'RESERVED';
      s.repo.reservations = [reservation({ id: 'a', startAt: inWindow() })];
      await s.svc.cancel('a', {}, auth);
      expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('FREE');
      expect(s.queueHooks.tableFreed).toHaveBeenCalledWith('r9');
    });

    it('leaves the table when another open booking needs it now', async () => {
      const s = setup();
      s.repo.tables.find((t) => t.id === 'r9')!.status = 'RESERVED';
      s.repo.reservations = [reservation({ id: 'a', startAt: inWindow() }), reservation({ id: 'next', startAt: at('19:25'), tableIds: ['r9'] })];
      await s.svc.noShow('a', {}, auth);
      expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('RESERVED');
      expect(s.queueHooks.tableFreed).not.toHaveBeenCalled();
    });

    it('does not touch an OCCUPIED or CLEANING table', async () => {
      const s = setup();
      s.repo.tables.find((t) => t.id === 'r9')!.status = 'OCCUPIED';
      s.repo.reservations = [reservation({ id: 'a', startAt: inWindow() })];
      await s.svc.cancel('a', {}, auth);
      expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('OCCUPIED');
    });

    it('does nothing before the reserve window (this booking never set the table)', async () => {
      const s = setup();
      s.repo.tables.find((t) => t.id === 'r9')!.status = 'RESERVED'; // set by hand
      s.repo.reservations = [reservation({ id: 'a', startAt: at('21:30') })];
      await s.svc.cancel('a', {}, auth);
      expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('RESERVED');
    });

    it('a later booking on the same table beyond the reserve window does not block the release', async () => {
      const s = setup();
      s.repo.tables.find((t) => t.id === 'r9')!.status = 'RESERVED';
      s.repo.reservations = [reservation({ id: 'a', startAt: inWindow() }), reservation({ id: 'later', startAt: at('22:00'), tableIds: ['r9'] })];
      await s.svc.cancel('a', {}, auth);
      expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('FREE');
    });
  });
});

describe('ReservationsService.seat', () => {
  it('claims every assigned table FREE/RESERVED to OCCUPIED and marks the booking SEATED', async () => {
    const s = setup();
    s.repo.tables.find((t) => t.id === 'r8')!.status = 'RESERVED';
    s.repo.reservations = [reservation({ id: 'a', tableIds: ['r7', 'r8'] })];
    const v = await s.svc.seat('a', {}, auth);
    expect(v.status).toBe('SEATED');
    expect(s.repo.tables.filter((t) => ['r7', 'r8'].includes(t.id)).map((t) => t.status)).toEqual(['OCCUPIED', 'OCCUPIED']);
    expect(s.repo.reservations[0].seatedAt).toEqual(NOW);
  });

  it('seats on other tables when the host picks them, replacing the assignment', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', tableIds: ['r9'] })];
    await s.svc.seat('a', { tableIds: ['r7'] }, auth);
    expect(s.repo.reservations[0].tables).toEqual([{ tableId: 'r7' }]);
    expect(s.repo.tables.find((t) => t.id === 'r7')!.status).toBe('OCCUPIED');
    expect(s.repo.tables.find((t) => t.id === 'r9')!.status).toBe('FREE');
  });

  it('TABLE_OCCUPIED (409, table id) when a table is in use, and the booking stays unseated', async () => {
    const s = setup();
    s.repo.tables.find((t) => t.id === 'r9')!.status = 'OCCUPIED';
    s.repo.reservations = [reservation({ id: 'a', tableIds: ['r9'] })];
    expect(await codeOf(s.svc.seat('a', {}, auth))).toMatchObject({ status: 409, code: 'TABLE_OCCUPIED', details: { tableId: 'r9' } });
    expect(s.repo.reservations[0].status).toBe('CONFIRMED');
  });

  it('TABLES_REQUIRED when nothing is assigned or given; BAD_STATUS from a closed booking', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', tableIds: [] }), reservation({ id: 'b', status: 'NO_SHOW' })];
    expect(await codeOf(s.svc.seat('a', {}, auth))).toMatchObject({ status: 400, code: 'TABLES_REQUIRED' });
    expect(await codeOf(s.svc.seat('b', {}, auth))).toMatchObject({ status: 409, code: 'RESERVATION_BAD_STATUS' });
  });

  it('an unconfirmed booking can be seated', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', status: 'UNCONFIRMED' })];
    expect((await s.svc.seat('a', {}, auth)).status).toBe('SEATED');
  });
});

describe('deposit endpoint and remind', () => {
  it('records a deposit once (PAID) and refuses a second', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    const v = await s.svc.recordDeposit('a', { amount: 1500, method: 'CASH', reference: undefined } as any, auth);
    expect(v.deposit).toMatchObject({ status: 'PAID', method: 'CASH', amount: '1500.00' });
    expect(await codeOf(s.svc.recordDeposit('a', { amount: 1500, method: 'CASH' } as any, auth))).toMatchObject({ status: 409, code: 'DEPOSIT_ALREADY_PAID' });
  });

  it('refuses a deposit on a closed booking', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', status: 'CANCELLED' })];
    expect(await codeOf(s.svc.recordDeposit('a', { amount: 100, method: 'UPI' } as any, auth))).toMatchObject({ code: 'RESERVATION_CLOSED' });
  });

  it('remind needs a phone and consent, then queues RES_REMINDER and stamps reminderSentAt', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a' }), reservation({ id: 'b', whatsappConsent: false }), reservation({ id: 'c', phoneE164: null })];
    await s.svc.remind('a', auth);
    expect(kinds(s)).toEqual(['RES_REMINDER']);
    expect(s.repo.reservations[0].reminderSentAt).toEqual(NOW);
    expect(await codeOf(s.svc.remind('b', auth))).toMatchObject({ status: 400, code: 'REMINDER_NOT_POSSIBLE' });
    expect(await codeOf(s.svc.remind('c', auth))).toMatchObject({ code: 'REMINDER_NOT_POSSIBLE' });
  });
});

describe('ReservationHooks bound by the service', () => {
  it('protectedTableIds: tables of open bookings starting within protectForWalkInMinutes', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ tableIds: ['r9'], startAt: at('19:45') }), // inside 60 min
      reservation({ tableIds: ['r8'], startAt: at('21:30') }), // later
      reservation({ tableIds: ['r7'], startAt: at('19:30'), status: 'CANCELLED' }),
      reservation({ tableIds: ['i1'], startAt: min(NOW, -20) }), // already late, still open
    ];
    expect([...(await s.hooks.protectedTableIds('o1', NOW))].sort()).toEqual(['i1', 'r9']);
  });

  it('protectedTableIds is empty when protection is off', async () => {
    const s = setup(cfg({ protectForWalkInMinutes: 0 }));
    s.repo.reservations = [reservation({ tableIds: ['r9'], startAt: at('19:30') })];
    expect((await s.hooks.protectedTableIds('o1', NOW)).size).toBe(0);
  });

  describe('applyDeposit', () => {
    const seated = (over: any = {}) =>
      reservation({ id: 'a', status: 'SEATED', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI', seatedAt: NOW, ...over });
    const input = (over: any = {}) => ({ orderId: 'o-1', outletId: 'o1', method: 'UPI' as const, amount: 1500, ...over });
    const withOrder = (s: ReturnType<typeof setup>) => s.repo.orders.push({ id: 'o-1', outletId: 'o1', tableId: 'r9', status: 'OPEN' });

    it('marks the deposit APPLIED with the order id', async () => {
      const s = setup();
      withOrder(s);
      s.repo.reservations = [seated()];
      await s.hooks.applyDeposit({} as any, input());
      expect(s.repo.reservations[0]).toMatchObject({ depositStatus: 'APPLIED', depositOrderId: 'o-1' });
    });

    it('accepts less than the deposit but never more, and the method must match', async () => {
      const s = setup();
      withOrder(s);
      s.repo.reservations = [seated()];
      expect(await codeOf(s.hooks.applyDeposit({} as any, input({ amount: 1500.01 })))).toMatchObject({ status: 400, code: 'DEPOSIT_EXCEEDS' });
      expect(await codeOf(s.hooks.applyDeposit({} as any, input({ method: 'CASH' })))).toMatchObject({ status: 400, code: 'DEPOSIT_METHOD_MISMATCH' });
      expect(s.repo.reservations[0].depositStatus).toBe('PAID');
      await s.hooks.applyDeposit({} as any, input({ amount: 1000 }));
      expect(s.repo.reservations[0].depositStatus).toBe('APPLIED');
    });

    it('refuses when no booking is seated on the table, when the deposit is not PAID, and the second time', async () => {
      const s = setup();
      withOrder(s);
      expect(await codeOf(s.hooks.applyDeposit({} as any, input()))).toMatchObject({ status: 409, code: 'RESERVATION_DEPOSIT_UNAVAILABLE' });
      s.repo.reservations = [seated()];
      await s.hooks.applyDeposit({} as any, input());
      expect(await codeOf(s.hooks.applyDeposit({} as any, input()))).toMatchObject({ code: 'RESERVATION_DEPOSIT_UNAVAILABLE' });
      s.repo.orders.push({ id: 'takeaway', outletId: 'o1', tableId: null, status: 'OPEN' });
      expect(await codeOf(s.hooks.applyDeposit({} as any, input({ orderId: 'takeaway' })))).toMatchObject({ code: 'RESERVATION_DEPOSIT_UNAVAILABLE' });
    });
  });

  describe('onOrderPaid (D-9 auto-complete)', () => {
    it('completes a SEATED booking when no unsettled order is left on its tables', async () => {
      const s = setup();
      s.repo.orders.push({ id: 'o-1', outletId: 'o1', tableId: 'r9', status: 'PAID' });
      s.repo.reservations = [reservation({ id: 'a', status: 'SEATED', seatedAt: NOW })];
      await s.hooks.onOrderPaid({} as any, 'o-1');
      expect(s.repo.reservations[0]).toMatchObject({ status: 'COMPLETED', closedReason: 'paid' });
      expect(s.realtime.publish).toHaveBeenCalledWith([expect.objectContaining({ event: 'reservation.updated', payload: { reservationId: 'a', status: 'COMPLETED' } })]);
    });

    it('keeps it SEATED while another order on its tables is unpaid', async () => {
      const s = setup();
      s.repo.orders.push({ id: 'o-1', outletId: 'o1', tableId: 'r9', status: 'PAID' });
      s.repo.reservations = [reservation({ id: 'a', status: 'SEATED', seatedAt: NOW })];
      s.repo.unsettled = 1;
      await s.hooks.onOrderPaid({} as any, 'o-1');
      expect(s.repo.reservations[0].status).toBe('SEATED');
    });

    it('does nothing for an order without a table or a table without a seated booking', async () => {
      const s = setup();
      s.repo.orders.push({ id: 'tk', outletId: 'o1', tableId: null, status: 'PAID' }, { id: 'o-2', outletId: 'o1', tableId: 'i1', status: 'PAID' });
      s.repo.reservations = [reservation({ id: 'a', status: 'SEATED', seatedAt: NOW })];
      await s.hooks.onOrderPaid({} as any, 'tk');
      await s.hooks.onOrderPaid({} as any, 'o-2');
      expect(s.repo.reservations[0].status).toBe('SEATED');
    });
  });

  describe('guestReply', () => {
    it('CONFIRM: UNCONFIRMED to CONFIRMED, RES_CONFIRM_ACK, lastReply stored, event published', async () => {
      const s = setup();
      s.repo.reservations = [reservation({ id: 'a', status: 'UNCONFIRMED' })];
      await s.hooks.guestReply('a', 'CONFIRM', 'CONFIRM', NOW);
      expect(s.repo.reservations[0]).toMatchObject({ status: 'CONFIRMED', lastReply: 'CONFIRM' });
      expect(kinds(s)).toEqual(['RES_CONFIRM_ACK']);
      expect(s.realtime.publish).toHaveBeenCalled();
    });

    it('CANCEL: cancels, leaves a PAID deposit alone, queues RES_CANCELLED', async () => {
      const s = setup();
      s.repo.reservations = [reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1500 as any })];
      await s.hooks.guestReply('a', 'CANCEL', 'CANCEL', NOW);
      expect(s.repo.reservations[0]).toMatchObject({ status: 'CANCELLED', depositStatus: 'PAID', closedReason: 'cancelled_by_guest', lastReply: 'CANCEL' });
      expect(kinds(s)).toEqual(['RES_CANCELLED']);
    });

    it('STATUS: sends the booking details (RES_CONFIRMED text); UNKNOWN only records the reply', async () => {
      const s = setup();
      s.repo.reservations = [reservation({ id: 'a' })];
      await s.hooks.guestReply('a', 'STATUS', 'STATUS', NOW);
      expect(kinds(s)).toEqual(['RES_CONFIRMED']);
      await s.hooks.guestReply('a', 'UNKNOWN', 'HELLO', NOW);
      expect(kinds(s)).toHaveLength(1);
      expect(s.repo.reservations[0].lastReply).toBe('HELLO');
    });

    it('a CONFIRM or CANCEL for a closed booking changes nothing', async () => {
      const s = setup();
      s.repo.reservations = [reservation({ id: 'a', status: 'NO_SHOW' })];
      await s.hooks.guestReply('a', 'CANCEL', 'CANCEL', NOW);
      await s.hooks.guestReply('a', 'CONFIRM', 'CONFIRM', NOW);
      expect(s.repo.reservations[0].status).toBe('NO_SHOW');
      expect(s.messaging.enqueueReservation).not.toHaveBeenCalled();
    });
  });
});

describe('ReservationsService.depositForOrder', () => {
  it('returns the PAID deposit of the booking seated on the order table, else null', async () => {
    const s = setup();
    s.repo.orders.push({ id: 'o-1', outletId: 'o1', tableId: 'r9', status: 'OPEN' }, { id: 'o-2', outletId: 'o1', tableId: 'i1', status: 'OPEN' }, { id: 'o-3', outletId: 'other', tableId: 'r9', status: 'OPEN' });
    s.repo.reservations = [reservation({ id: 'a', status: 'SEATED', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI' })];
    expect(await s.svc.depositForOrder('o-1', auth)).toEqual({ reservationId: 'a', amount: '1500.00', method: 'UPI' });
    expect(await s.svc.depositForOrder('o-2', auth)).toEqual({ reservationId: null });
    expect(await s.svc.depositForOrder('o-3', auth)).toEqual({ reservationId: null });
    expect(await s.svc.depositForOrder('zz', auth)).toEqual({ reservationId: null });
  });
});

describe('ReservationHooks unbound', () => {
  it('is harmless: no protected tables, no auto-complete, deposits refused', async () => {
    const hooks = new ReservationHooks();
    expect((await hooks.protectedTableIds('o1')).size).toBe(0);
    await expect(hooks.onOrderPaid({} as any, 'x')).resolves.toBeUndefined();
    expect(await codeOf(hooks.applyDeposit({} as any, { orderId: 'x', outletId: 'o1', method: 'UPI', amount: 1 }))).toMatchObject({ status: 409, code: 'RESERVATION_DEPOSIT_UNAVAILABLE' });
  });

  it('protectedTableIds never throws into the queue', async () => {
    const hooks = new ReservationHooks();
    hooks.bind({ protectedTableIds: async () => { throw new Error('db down'); } } as any);
    expect((await hooks.protectedTableIds('o1')).size).toBe(0);
  });
});
