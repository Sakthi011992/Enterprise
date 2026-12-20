import { TenantContext } from '../../common/tenancy/tenant-context';
import { QueuePublicService } from './queue-public.service';
import { QueueRateLimiter } from './queue-rate-limiter';
import { QueueService } from './queue.service';
import { cfg, codeOf, entry, FakeQueueRepo, NOW, OUTLET } from './queue-test-kit';

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

function setup(config = cfg({ selfJoin: true })) {
  const repo = new FakeQueueRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const messaging: any = { enqueue: jest.fn(async () => undefined) };
  const realtime: any = { publish: jest.fn() };
  const queue = new QueueService(repo as any, configSvc, messaging, {} as any, {} as any, {} as any, realtime, {} as any);
  const limiter = new QueueRateLimiter();
  const svc = new QueuePublicService(repo as any, configSvc, queue, limiter);
  return { svc, repo, messaging, realtime, limiter };
}

const body = (over: any = {}) => ({ guestName: 'Deepa Nair', phone: '9123456789', partySize: 2, whatsappConsent: true, ...over });

describe('QueuePublicService.join', () => {
  it('creates a SELF entry with a public token and answers position and ETA', async () => {
    const { svc, repo, messaging } = setup();
    const r = await svc.join('PB01', body(), '1.1.1.1');
    expect(r).toEqual({ publicToken: expect.stringMatching(/^[0-9a-f]{32}$/), token: 'W-001', position: 1, etaMinutes: 10 });
    expect(repo.entries[0]).toMatchObject({ source: 'SELF', whatsappConsent: true, phoneE164: '+919123456789', createdById: null, tenantId: 't1', outletId: 'o1' });
    expect(messaging.enqueue.mock.calls[0][2]).toBe('TOKEN_CREATED');
  });

  it('sets the tenant context from the outlet code', async () => {
    const { svc } = setup();
    await TenantContext.run({}, async () => {
      await svc.join('PB01', body(), '1.1.1.1');
      expect(TenantContext.get()).toMatchObject({ tenantId: 't1', outletId: 'o1' });
    });
  });

  it('404 for an unknown outlet code', async () => {
    const { svc } = setup();
    expect(await codeOf(svc.join('NOPE', body(), 'ip'))).toMatchObject({ status: 404, code: 'OUTLET_NOT_FOUND' });
  });

  it('SELF_JOIN_OFF (403) when the outlet does not allow it', async () => {
    const { svc, repo } = setup(cfg({ selfJoin: false }));
    expect(await codeOf(svc.join('PB01', body(), 'ip'))).toMatchObject({ status: 403, code: 'SELF_JOIN_OFF' });
    expect(repo.entries).toHaveLength(0);
  });

  it('SELF_JOIN_OFF when the whole queue is disabled', async () => {
    const { svc } = setup(cfg({ selfJoin: true, enabled: false }));
    expect(await codeOf(svc.join('PB01', body(), 'ip'))).toMatchObject({ code: 'SELF_JOIN_OFF' });
  });

  it('QUEUE_PAUSED (403) while paused', async () => {
    const { svc, repo } = setup(cfg({ selfJoin: true, paused: true }));
    expect(await codeOf(svc.join('PB01', body(), 'ip'))).toMatchObject({ status: 403, code: 'QUEUE_PAUSED' });
    expect(repo.entries).toHaveLength(0);
  });

  it('validates name, phone and consent with the stable codes', async () => {
    const { svc } = setup();
    expect(await codeOf(svc.join('PB01', body({ guestName: '' }), 'ip'))).toMatchObject({ status: 400, code: 'GUEST_NAME_REQUIRED' });
    expect(await codeOf(svc.join('PB01', body({ phone: '12345678' }), 'ip'))).toMatchObject({ status: 400, code: 'PHONE_INVALID' });
    expect(await codeOf(svc.join('PB01', body({ phone: undefined }), 'ip'))).toMatchObject({ code: 'PHONE_INVALID' });
    expect(await codeOf(svc.join('PB01', body({ whatsappConsent: false }), 'ip'))).toMatchObject({ status: 400, code: 'CONSENT_REQUIRED' });
    expect(await codeOf(svc.join('PB01', body({ whatsappConsent: undefined }), 'ip'))).toMatchObject({ code: 'CONSENT_REQUIRED' });
  });

  it('AREA_NOT_FOUND for an unknown preferred area; accepts a real one', async () => {
    const { svc, repo } = setup();
    expect(await codeOf(svc.join('PB01', body({ areaId: 'nope' }), 'ip'))).toMatchObject({ status: 404, code: 'AREA_NOT_FOUND' });
    await svc.join('PB01', body({ areaId: 'a-roof' }), 'ip');
    expect(repo.entries[0].areaId).toBe('a-roof');
  });

  it('ALREADY_IN_QUEUE (409) when that phone has an active entry today, with its publicToken', async () => {
    const { svc, repo } = setup();
    const first = await svc.join('PB01', body(), 'ip');
    const err = await codeOf(svc.join('PB01', body({ phone: '+91 91234 56789' }), 'ip2'));
    expect(err).toMatchObject({ status: 409, code: 'ALREADY_IN_QUEUE' });
    expect(err.details).toEqual({ publicToken: first.publicToken });
    expect(repo.entries).toHaveLength(1);
  });

  it('a phone whose earlier entry is closed can join again', async () => {
    const { svc, repo } = setup();
    await svc.join('PB01', body(), 'ip');
    repo.entries[0].status = 'CANCELLED';
    expect((await svc.join('PB01', body(), 'ip')).token).toBe('W-002');
  });

  it('limits a phone to 3 joins an hour', async () => {
    const { svc, repo } = setup();
    for (let i = 0; i < 3; i++) {
      await svc.join('PB01', body(), `ip${i}`);
      repo.entries[repo.entries.length - 1].status = 'CANCELLED'; // leaves, so ALREADY_IN_QUEUE does not hide the limit
    }
    expect(await codeOf(svc.join('PB01', body(), 'ip9'))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    expect(repo.entries).toHaveLength(3);
  });

  it('limits an IP to 10 joins a minute', async () => {
    const { svc } = setup();
    for (let i = 0; i < 10; i++) {
      await svc.join('PB01', body({ phone: `91234567${String(10 + i)}` }), '9.9.9.9');
    }
    expect(await codeOf(svc.join('PB01', body({ phone: '9123456799' }), '9.9.9.9'))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    await svc.join('PB01', body({ phone: '9123456798' }), '8.8.8.8');
  });

  it('does not count an ALREADY_IN_QUEUE answer against the phone limit', async () => {
    const { svc, limiter } = setup();
    await svc.join('PB01', body(), 'ip');
    for (let i = 0; i < 4; i++) await codeOf(svc.join('PB01', body(), `x${i}`));
    expect((limiter as any).hits.get(`joinPerPhone:${[...(limiter as any).hits.keys()].find((k: string) => k.startsWith('joinPerPhone:'))!.split(':')[1]}`).list).toHaveLength(1);
  });
});

describe('QueuePublicService.info', () => {
  it('is open when enabled and not paused, with areas and the wait per group', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ partySize: 2 }), entry({ partySize: 2 })];
    expect(await svc.info('PB01', 'ip')).toEqual({
      outletName: 'Pegs & Bottles',
      open: true,
      selfJoin: true,
      areas: repo.areas,
      waitByGroup: { A: 25, B: 10, C: 10 },
    });
  });

  it('open is false while paused or disabled, and selfJoin follows the config', async () => {
    expect(await setup(cfg({ selfJoin: true, paused: true })).svc.info('PB01', 'ip')).toMatchObject({ open: false, selfJoin: true });
    expect(await setup(cfg({ enabled: false })).svc.info('PB01', 'ip')).toMatchObject({ open: false, selfJoin: false });
    expect(await setup(cfg({ selfJoin: false })).svc.info('PB01', 'ip')).toMatchObject({ open: true, selfJoin: false });
  });

  it('404 for an unknown outlet', async () => {
    expect(await codeOf(setup().svc.info('NOPE', 'ip'))).toMatchObject({ status: 404, code: 'OUTLET_NOT_FOUND' });
  });
});

describe('QueuePublicService status and cancel', () => {
  it('shows token, status, position, ETA and the grace deadline, and no personal data', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'a', partySize: 2 }), entry({ id: 'b', partySize: 2, publicToken: 'tok-b', guestName: 'Deepa Nair' })];
    const s = await svc.status('tok-b', 'ip');
    expect(s).toEqual({ outletName: 'Pegs & Bottles', token: expect.any(String), status: 'WAITING', position: 2, etaMinutes: 20, calledAt: null, graceUntil: null, partySize: 2, joinedAt: expect.any(String) });
    expect(JSON.stringify(s)).not.toContain('Deepa');
  });

  it('a CALLED entry shows calledAt and graceUntil and no ETA', async () => {
    const { svc, repo } = setup();
    const calledAt = new Date(NOW.getTime() - 60_000);
    const graceUntil = new Date(NOW.getTime() + 9 * 60_000);
    repo.entries = [entry({ publicToken: 'tok', status: 'CALLED', calledAt, graceUntil })];
    expect(await svc.status('tok', 'ip')).toMatchObject({ status: 'CALLED', position: 1, etaMinutes: null, calledAt: calledAt.toISOString(), graceUntil: graceUntil.toISOString() });
  });

  it('a closed entry has no position', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ publicToken: 'tok', status: 'SEATED' })];
    expect(await svc.status('tok', 'ip')).toMatchObject({ status: 'SEATED', position: null, etaMinutes: null });
  });

  it('404 for an unknown token', async () => {
    expect(await codeOf(setup().svc.status('nope', 'ip'))).toMatchObject({ status: 404, code: 'QUEUE_ENTRY_NOT_FOUND' });
  });

  it('leave queue cancels, queues a CANCELLED message and tells the host screen', async () => {
    const { svc, repo, messaging, realtime } = setup();
    repo.entries = [entry({ id: 'e', publicToken: 'tok' })];
    const s = await svc.cancel('tok', 'ip');
    expect(s).toMatchObject({ status: 'CANCELLED', position: null });
    expect(repo.entries[0]).toMatchObject({ status: 'CANCELLED', closedReason: 'cancelled_by_guest' });
    expect(messaging.enqueue.mock.calls.map((c: any[]) => c[2])).toEqual(['CANCELLED']);
    expect(realtime.publish.mock.calls[0][0][0]).toMatchObject({ event: 'queue.updated', payload: { entryId: 'e', status: 'CANCELLED' } });
  });

  it('leaving twice is fine and sends nothing more; a seated or no-show entry cannot be cancelled', async () => {
    const { svc, repo, messaging } = setup();
    repo.entries = [entry({ publicToken: 'a', status: 'CANCELLED' }), entry({ publicToken: 'b', status: 'SEATED' }), entry({ publicToken: 'c', status: 'NO_SHOW' })];
    expect(await svc.cancel('a', 'ip')).toMatchObject({ status: 'CANCELLED' });
    expect(await codeOf(svc.cancel('b', 'ip'))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
    expect(await codeOf(svc.cancel('c', 'ip'))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });

  it('polling the status page is allowed more often than joining (120/min per IP)', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ publicToken: 'tok' })];
    for (let i = 0; i < 120; i++) await svc.status('tok', 'same-ip');
    expect(await codeOf(svc.status('tok', 'same-ip'))).toMatchObject({ status: 429 });
  });
});

describe('outlet fixture', () => {
  it('is the Pegs & Bottles demo outlet', () => {
    expect(OUTLET.code).toBe('PB01');
  });
});
