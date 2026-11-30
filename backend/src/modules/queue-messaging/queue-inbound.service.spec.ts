jest.mock('../queue/queue.service', () => ({ QueueService: class {} }), { virtual: true });
import { QueueInboundService } from './queue-inbound.service';
import { hashToken } from '../auth/token.util';

const now = new Date('2026-11-30T15:00:00Z'); // 20:30 IST, business date 2026-11-30
const PHONE = '+919876543210';
const mkEntry = (over: any = {}): any => ({
  id: 'e1',
  tenantId: 't1',
  outletId: 'o1',
  businessDate: new Date('2026-11-30T00:00:00Z'),
  token: 'W-001',
  guestName: 'Priya',
  phoneE164: PHONE,
  whatsappConsent: true,
  status: 'CALLED',
  graceExtended: false,
  quotedMinutes: 10,
  publicToken: 'pub',
  ...over,
});

function setup(opts: { active?: any[]; latest?: any; soleTenant?: string | null; reservations?: any[]; hooks?: any } = {}) {
  const repo: any = {
    findActiveByPhoneHash: jest.fn(async () => opts.active ?? []),
    findLatestByPhoneHash: jest.fn(async () => opts.latest ?? null),
    outletTimezone: jest.fn(async () => 'Asia/Kolkata'),
    soleTenantId: jest.fn(async () => (opts.soleTenant === undefined ? null : opts.soleTenant)),
    createInbound: jest.fn(async () => ({})),
    createMessage: jest.fn(async () => ({})),
    setLastReply: jest.fn(async () => undefined),
    hasOutMessageSince: jest.fn(async () => false),
    transaction: jest.fn(async (fn: any) => fn({})),
    findUpcomingReservationsByPhoneHash: jest.fn(async () => opts.reservations ?? []),
  };
  const messaging: any = { enqueue: jest.fn(async () => undefined) };
  const config: any = { get: jest.fn(async () => ({ defaultLocale: 'en' })) };
  const realtime: any = { publish: jest.fn() };
  const queue: any = {
    statusOf: jest.fn(async () => ({ token: 'W-001', position: 3, etaMinutes: 15, status: 'WAITING' })),
    cancelBySystem: jest.fn(async () => undefined),
    extendGrace: jest.fn(async () => ({ extended: true, entry: mkEntry({ graceExtended: true }) })),
  };
  return { svc: new QueueInboundService(repo, messaging, config, realtime, queue, opts.hooks), repo, messaging, realtime, queue };
}
const kindOf = (s: ReturnType<typeof setup>, i = 0) => s.messaging.enqueue.mock.calls[i][2];

describe('QueueInboundService.handle', () => {
  it('looks the entry up by sha256 of the normalised number', async () => {
    const s = setup({ active: [mkEntry()] });
    await s.svc.handle('98765 43210', 'status', now);
    expect(s.repo.findActiveByPhoneHash).toHaveBeenCalledWith(hashToken(PHONE));
  });

  it('STATUS replies with position and ETA, stores the IN message, sets lastReply and publishes queue.reply', async () => {
    const s = setup({ active: [mkEntry({ status: 'WAITING' })] });
    const r = await s.svc.handle(PHONE, 'Status', now);
    expect(r).toEqual({ handled: 'STATUS', entryId: 'e1' });
    expect(s.repo.createInbound).toHaveBeenCalledWith(expect.objectContaining({ tenantId: 't1', entryId: 'e1', body: 'Status' }));
    expect(kindOf(s)).toBe('STATUS');
    expect(s.messaging.enqueue.mock.calls[0][3]).toEqual({ position: '3', eta: '15' });
    expect(s.repo.setLastReply).toHaveBeenCalledWith('e1', 'STATUS');
    expect(s.realtime.publish).toHaveBeenCalledWith([expect.objectContaining({ event: 'queue.reply', payload: { entryId: 'e1', keyword: 'STATUS' } })]);
  });

  it('CANCEL calls cancelBySystem and sends CANCELLED when the service did not', async () => {
    const s = setup({ active: [mkEntry({ status: 'WAITING' })] });
    const r = await s.svc.handle(PHONE, 'cancel', now);
    expect(r.handled).toBe('CANCEL');
    expect(s.queue.cancelBySystem).toHaveBeenCalledWith('e1');
    expect(kindOf(s)).toBe('CANCELLED');
  });

  it('CANCEL does not send a second CANCELLED when cancelBySystem already queued one', async () => {
    const s = setup({ active: [mkEntry({ status: 'WAITING' })] });
    s.repo.hasOutMessageSince.mockResolvedValue(true);
    await s.svc.handle(PHONE, 'STOP', now);
    expect(s.messaging.enqueue).not.toHaveBeenCalled();
  });

  it('LATE on a CALLED entry extends once and sends GRACE_EXTENDED', async () => {
    const s = setup({ active: [mkEntry()] });
    const r = await s.svc.handle(PHONE, '5 MIN', now);
    expect(r.handled).toBe('LATE');
    expect(s.queue.extendGrace).toHaveBeenCalledWith('e1');
    expect(kindOf(s)).toBe('GRACE_EXTENDED');
    expect(s.repo.setLastReply).toHaveBeenCalledWith('e1', '5 MIN');
  });

  it('a second LATE (already extended) sends GRACE_REFUSED without extending', async () => {
    const s = setup({ active: [mkEntry({ graceExtended: true })] });
    await s.svc.handle(PHONE, '5 min', now);
    expect(s.queue.extendGrace).not.toHaveBeenCalled();
    expect(kindOf(s)).toBe('GRACE_REFUSED');
  });

  it('LATE is refused when extendGrace reports no extension', async () => {
    const s = setup({ active: [mkEntry()] });
    s.queue.extendGrace.mockResolvedValue({ extended: false, entry: mkEntry() });
    await s.svc.handle(PHONE, 'late', now);
    expect(kindOf(s)).toBe('GRACE_REFUSED');
  });

  it('LATE while still WAITING is refused', async () => {
    const s = setup({ active: [mkEntry({ status: 'WAITING' })] });
    await s.svc.handle(PHONE, '5', now);
    expect(s.queue.extendGrace).not.toHaveBeenCalled();
    expect(kindOf(s)).toBe('GRACE_REFUSED');
  });

  it('unknown text gets HELP', async () => {
    const s = setup({ active: [mkEntry()] });
    const r = await s.svc.handle(PHONE, 'hello there', now);
    expect(r).toEqual({ handled: 'UNKNOWN', entryId: 'e1' });
    expect(kindOf(s)).toBe('HELP');
  });

  it('ignores an active entry from a previous business date', async () => {
    const s = setup({ active: [mkEntry({ businessDate: new Date('2026-11-29T00:00:00Z') })], soleTenant: 't1' });
    const r = await s.svc.handle(PHONE, 'status', now);
    expect(r.entryId).toBeNull();
    expect(s.queue.statusOf).not.toHaveBeenCalled();
  });

  it('CANCEL from a number whose entry is closed cancels nothing and gets HELP', async () => {
    const s = setup({ latest: mkEntry({ status: 'SEATED' }) });
    const r = await s.svc.handle(PHONE, 'cancel', now);
    expect(r.handled).toBe('CANCEL');
    expect(s.queue.cancelBySystem).not.toHaveBeenCalled();
    expect(kindOf(s)).toBe('HELP');
    expect(s.repo.setLastReply).not.toHaveBeenCalled();
    expect(s.realtime.publish).not.toHaveBeenCalled();
  });

  it('an unknown number on a single-tenant deployment gets HELP with no entry', async () => {
    const s = setup({ soleTenant: 't1' });
    const r = await s.svc.handle(PHONE, 'STATUS', now);
    expect(r).toEqual({ handled: 'STATUS', entryId: null });
    expect(s.repo.createInbound).toHaveBeenCalledWith(expect.objectContaining({ tenantId: 't1', entryId: null }));
    expect(s.repo.createMessage).toHaveBeenCalledWith(undefined, expect.objectContaining({ entryId: null, kind: 'HELP', toE164: PHONE, tenantId: 't1' }));
  });

  it('an unknown number with no resolvable tenant stores and sends nothing', async () => {
    const s = setup({ soleTenant: null });
    const r = await s.svc.handle(PHONE, 'STATUS', now);
    expect(r.entryId).toBeNull();
    expect(s.repo.createInbound).not.toHaveBeenCalled();
    expect(s.repo.createMessage).not.toHaveBeenCalled();
  });

  it('an unparseable number is ignored', async () => {
    const s = setup();
    expect(await s.svc.handle('abc', 'STATUS', now)).toEqual({ handled: 'UNKNOWN', entryId: null });
    expect(s.repo.findActiveByPhoneHash).not.toHaveBeenCalled();
  });
});

describe('QueueInboundService.handle: booking replies (Phase 6)', () => {
  const mkRes = (over: any = {}): any => ({
    id: 'res1', tenantId: 't1', outletId: 'o1', phoneE164: PHONE, status: 'UNCONFIRMED', startAt: new Date('2026-11-30T17:00:00Z'), ...over,
  });
  const hooksMock = () => ({ guestReply: jest.fn(async () => undefined) });

  it('routes CONFIRM to the booking (queue untouched): inbound row, hook call, result with reservationId', async () => {
    const hooks = hooksMock();
    const s = setup({ reservations: [mkRes()], hooks });
    const r = await s.svc.handle(PHONE, ' confirm ', now);
    expect(r).toEqual({ handled: 'CONFIRM', entryId: null, reservationId: 'res1' });
    expect(s.repo.createInbound).toHaveBeenCalledWith(expect.objectContaining({ tenantId: 't1', entryId: null, reservationId: 'res1', body: ' confirm ' }));
    expect(hooks.guestReply).toHaveBeenCalledWith('res1', 'CONFIRM', 'CONFIRM', now);
    expect(s.queue.statusOf).not.toHaveBeenCalled();
    expect(s.messaging.enqueue).not.toHaveBeenCalled();
  });

  it('looks for bookings starting from 2 h ago to 24 h ahead by the number hash', async () => {
    const s = setup({ reservations: [mkRes()], hooks: hooksMock() });
    await s.svc.handle(PHONE, 'status', now);
    expect(s.repo.findUpcomingReservationsByPhoneHash).toHaveBeenCalledWith(
      hashToken(PHONE),
      new Date(now.getTime() - 2 * 60 * 60_000),
      new Date(now.getTime() + 24 * 60 * 60_000),
    );
  });

  it('CANCEL and STATUS go to the booking too', async () => {
    const hooks = hooksMock();
    const s = setup({ reservations: [mkRes({ status: 'CONFIRMED' })], hooks });
    expect((await s.svc.handle(PHONE, 'CANCEL', now)).handled).toBe('CANCEL');
    expect((await s.svc.handle(PHONE, 'where', now)).handled).toBe('STATUS');
    expect(hooks.guestReply.mock.calls.map((c: any[]) => c[1])).toEqual(['CANCEL', 'STATUS']);
  });

  it('anything else gets HELP, still recorded on the booking', async () => {
    const hooks = hooksMock();
    const s = setup({ reservations: [mkRes()], hooks });
    const r = await s.svc.handle(PHONE, 'hello', now);
    expect(r).toEqual({ handled: 'UNKNOWN', entryId: null, reservationId: 'res1' });
    expect(hooks.guestReply).toHaveBeenCalledWith('res1', 'UNKNOWN', 'HELLO', now);
    expect(s.repo.createMessage).toHaveBeenCalledWith(undefined, expect.objectContaining({ entryId: null, reservationId: 'res1', kind: 'HELP', toE164: PHONE }));
  });

  it('an active queue entry today wins over a booking (queue handling unchanged)', async () => {
    const hooks = hooksMock();
    const s = setup({ active: [mkEntry({ status: 'WAITING' })], reservations: [mkRes()], hooks });
    const r = await s.svc.handle(PHONE, 'CANCEL', now);
    expect(r).toEqual({ handled: 'CANCEL', entryId: 'e1' });
    expect(s.queue.cancelBySystem).toHaveBeenCalledWith('e1');
    expect(hooks.guestReply).not.toHaveBeenCalled();
    expect(s.repo.findUpcomingReservationsByPhoneHash).not.toHaveBeenCalled();
  });

  it('a booking beats an old closed queue entry; with no booking the old HELP path stays', async () => {
    const hooks = hooksMock();
    const withRes = setup({ latest: mkEntry({ status: 'SEATED' }), reservations: [mkRes()], hooks });
    expect((await withRes.svc.handle(PHONE, 'confirm', now)).reservationId).toBe('res1');
    const without = setup({ latest: mkEntry({ status: 'SEATED' }), hooks });
    const r = await without.svc.handle(PHONE, 'confirm', now);
    expect(r.entryId).toBe('e1');
    expect(hooks.guestReply).toHaveBeenCalledTimes(1);
  });

  it('is skipped entirely when reservations are not wired (no ReservationHooks)', async () => {
    const s = setup({ reservations: [mkRes()] });
    await s.svc.handle(PHONE, 'confirm', now);
    expect(s.repo.findUpcomingReservationsByPhoneHash).not.toHaveBeenCalled();
  });
});
