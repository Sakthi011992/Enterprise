import { ReservationHooks } from './reservation-hooks';
import { ReservationsJobsService } from './reservations-jobs.service';
import { ReservationsService } from './reservations.service';
import { at, cfg, fakeOrdersRepo, FakeReservationsRepo, NOW, reservation } from './reservations-test-kit';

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
  const queueHooks: any = { tableFreed: jest.fn() };
  const svc = new ReservationsService(repo as any, configSvc, messaging, fakeOrdersRepo(repo) as any, realtime, new ReservationHooks(), undefined, queueHooks);
  const notifications: any = { notify: jest.fn(async () => ['u1', 'u2']) };
  const jobs = new ReservationsJobsService(repo as any, configSvc, svc, notifications, realtime);
  return { jobs, repo, messaging, realtime, notifications, queueHooks };
}
const table = (s: ReturnType<typeof setup>, id: string) => s.repo.tables.find((t) => t.id === id)!;
const kinds = (s: ReturnType<typeof setup>) => s.messaging.enqueueReservation.mock.calls.map((c: any[]) => c[2]);

describe('reminder (a)', () => {
  it('is sent once, from reminderHoursBefore on, to a guest with consent', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', startAt: at('21:30') }), reservation({ id: 'u', startAt: at('21:00'), status: 'UNCONFIRMED' })];
    expect((await s.jobs.runJobs(NOW)).reminded).toBe(2);
    expect(kinds(s)).toEqual(['RES_REMINDER', 'RES_REMINDER']);
    expect(s.repo.reservations[0].reminderSentAt).toEqual(NOW);
    expect((await s.jobs.runJobs(new Date(NOW.getTime() + 60_000))).reminded).toBe(0);
    expect(s.messaging.enqueueReservation).toHaveBeenCalledTimes(2);
  });

  it('waits until the window opens, skips guests without consent or phone, and is off at 0 hours', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'early', startAt: at('23:00') }), // window opens 20:00
      reservation({ id: 'noconsent', startAt: at('21:30'), whatsappConsent: false }),
      reservation({ id: 'nophone', startAt: at('21:30'), phoneE164: null }),
    ];
    expect((await s.jobs.runJobs(NOW)).reminded).toBe(0);
    const off = setup(cfg({ reminderHoursBefore: 0 }));
    off.repo.reservations = [reservation({ startAt: at('19:30') })];
    expect((await off.jobs.runJobs(NOW)).reminded).toBe(0);
  });

  it('is not sent after the booking time', async () => {
    const s = setup(cfg({ autoNoShowAfterMinutes: 0 }));
    s.repo.reservations = [reservation({ startAt: at('18:50') })];
    expect((await s.jobs.runJobs(NOW)).reminded).toBe(0);
  });
});

describe('reserve tables (b)', () => {
  it('turns a FREE table RESERVED once the window begins, and only FREE ones', async () => {
    const s = setup();
    table(s, 'r8').status = 'OCCUPIED';
    table(s, 'i1').status = 'CLEANING';
    s.repo.reservations = [
      reservation({ id: 'a', startAt: at('19:20'), tableIds: ['r9', 'r8', 'i1', 'i2'] }),
      reservation({ id: 'later', startAt: at('21:30'), tableIds: ['r7'] }),
    ];
    table(s, 'i2').status = 'RESERVED';
    const r = await s.jobs.runJobs(NOW);
    expect(r.reserved).toBe(1);
    expect(table(s, 'r9').status).toBe('RESERVED');
    expect(table(s, 'r8').status).toBe('OCCUPIED');
    expect(table(s, 'i1').status).toBe('CLEANING');
    expect(table(s, 'r7').status).toBe('FREE'); // 30 minutes before 21:30 has not come yet
  });

  it('is repeatable: a table already RESERVED stays RESERVED, a booking without tables is skipped', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ startAt: at('19:20') }), reservation({ startAt: at('19:20'), tableIds: [] })];
    await s.jobs.runJobs(NOW);
    expect((await s.jobs.runJobs(NOW)).reserved).toBe(0);
    expect(table(s, 'r9').status).toBe('RESERVED');
  });
});

describe('hold alert (c)', () => {
  it('alerts the hosts once at startAt + holdMinutes', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', startAt: at('18:40'), guestName: 'Arjun N' })]; // hold over at 18:55, no-show at 19:10
    expect((await s.jobs.runJobs(NOW)).alerted).toBe(1);
    expect(s.notifications.notify).toHaveBeenCalledWith(
      expect.objectContaining({ tenantId: 't1', outletId: 'o1', permissionKey: 'reservations', type: 'reservation_hold', data: { reservationId: 'a' } }),
    );
    const events = s.realtime.publish.mock.calls[0][0];
    expect(events.map((e: any) => [e.scope, e.event])).toEqual([['user', 'reservation.hold'], ['user', 'reservation.hold'], ['outlet', 'reservation.updated']]);
    expect(s.repo.reservations[0].holdAlertedAt).toEqual(NOW);
    expect((await s.jobs.runJobs(new Date(NOW.getTime() + 60_000))).alerted).toBe(0);
    expect(s.notifications.notify).toHaveBeenCalledTimes(1);
  });

  it('does not alert inside the hold time', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ startAt: at('18:50') })];
    expect((await s.jobs.runJobs(NOW)).alerted).toBe(0);
    expect(s.notifications.notify).not.toHaveBeenCalled();
  });
});

describe('auto no-show (d)', () => {
  it('marks NO_SHOW at startAt + autoNoShowAfterMinutes, forfeits a PAID deposit, releases its RESERVED tables, queues RES_NO_SHOW', async () => {
    const s = setup();
    table(s, 'r9').status = 'RESERVED';
    s.repo.reservations = [reservation({ id: 'a', startAt: at('18:25'), depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'UPI' })];
    expect(await s.jobs.runJobs(NOW)).toMatchObject({ noShows: 1, alerted: 0, reminded: 0 });
    expect(s.repo.reservations[0]).toMatchObject({ status: 'NO_SHOW', depositStatus: 'FORFEITED', closedReason: 'no_show' });
    expect(table(s, 'r9').status).toBe('FREE');
    expect(s.queueHooks.tableFreed).toHaveBeenCalledWith('r9');
    expect(kinds(s)).toEqual(['RES_NO_SHOW']);
  });

  it('releases only its own tables: one another booking needs now stays RESERVED, an OCCUPIED one is untouched', async () => {
    const s = setup();
    table(s, 'r9').status = 'RESERVED';
    table(s, 'r8').status = 'RESERVED';
    table(s, 'r7').status = 'OCCUPIED';
    s.repo.reservations = [
      reservation({ id: 'a', startAt: at('18:25'), tableIds: ['r9', 'r8', 'r7'] }),
      reservation({ id: 'next', startAt: at('19:20'), tableIds: ['r8'] }),
    ];
    await s.jobs.runJobs(NOW);
    expect(table(s, 'r9').status).toBe('FREE');
    expect(table(s, 'r8').status).toBe('RESERVED');
    expect(table(s, 'r7').status).toBe('OCCUPIED');
  });

  it('is off when autoNoShowAfterMinutes is 0', async () => {
    const s = setup(cfg({ autoNoShowAfterMinutes: 0 }));
    s.repo.reservations = [reservation({ startAt: at('17:00') })];
    expect((await s.jobs.runJobs(NOW)).noShows).toBe(0);
    expect(s.repo.reservations[0].status).toBe('CONFIRMED');
  });

  it('ignores seated, closed and far-away bookings, and survives one failing booking', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'seated', status: 'SEATED', startAt: at('17:00') }),
      reservation({ id: 'done', status: 'CANCELLED', startAt: at('17:00') }),
      reservation({ id: 'far', startAt: at('21:30', '2026-12-09') }),
    ];
    expect(await s.jobs.runJobs(NOW)).toEqual({ reminded: 0, reserved: 0, alerted: 0, noShows: 0 });
    // One booking blowing up does not stop the rest.
    s.repo.reservations = [reservation({ id: 'bad', startAt: at('18:25') }), reservation({ id: 'ok', startAt: at('18:25'), tableIds: ['r8'] })];
    const real = s.repo.transition;
    s.repo.transition = async (tx: unknown, id: string, from: string[], data: any) => {
      if (id === 'bad') throw new Error('boom');
      return real(tx, id, from, data);
    };
    expect((await s.jobs.runJobs(NOW)).noShows).toBe(1);
  });
});
