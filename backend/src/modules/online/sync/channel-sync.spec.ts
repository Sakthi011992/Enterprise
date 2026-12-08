import { encrypt } from '../../../common/crypto/secret-box';
import { ChannelProviderDriver, SyncResult } from '../providers/channel-provider';
import { MockChannelProvider } from '../providers/mock.provider';
import { ChannelSyncRepository } from './channel-sync.repository';
import { ChannelSyncService } from './channel-sync.service';
import { ChannelSyncWorker } from './channel-sync.worker';
import { backoffMs, BACKOFF_MS, CLAIM_LEASE_MS } from './sync.types';

const NOW = new Date('2026-12-20T10:00:00.000Z');
const auth: any = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} };
const KEY = '0'.repeat(64);

type Job = any;

const statusOf = async (p: Promise<unknown>): Promise<number | undefined> => {
  try {
    await p;
  } catch (e) {
    return (e as { getStatus?: () => number }).getStatus?.();
  }
  throw new Error('expected the call to fail');
};

class FakeRepo {
  jobs: Job[] = [];
  channels: any[] = [
    { id: 'c-swiggy', tenantId: 't1', outletId: 'o1', kind: 'SWIGGY', provider: 'MOCK', storeRefId: 'MAIN', pausedUntil: null },
    { id: 'c-up', tenantId: 't1', outletId: 'o1', kind: 'ZOMATO', provider: 'URBANPIPER', storeRefId: 'MAIN', pausedUntil: null },
    { id: 'c-own', tenantId: 't1', outletId: 'o1', kind: 'OWN', provider: 'NONE', storeRefId: null, pausedUntil: null },
  ];
  credential: any = null;
  orders = [{ id: 'ord1', externalId: 'ext-1', displayNumber: 'SWG-4821' }];
  events: any[] = [];
  notifications: any[] = [];
  audits: any[] = [];
  private seq = 0;

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  findChannel = async (id: string) => this.channels.find((c) => c.id === id) ?? null;
  storeRefFor = async (c: { storeRefId: string | null }) => c.storeRefId ?? 'OUTLET';
  createJob = async (_tx: unknown, data: any) => {
    const job = { id: `j${++this.seq}`, status: 'PENDING', attempts: 0, nextAttemptAt: NOW, referenceId: null, lastError: null, response: null, createdAt: NOW, updatedAt: NOW, onlineOrderId: null, ...data };
    this.jobs.push(job);
    return job;
  };
  claimDue = async (now: Date, limit: number, lease: number) => {
    const due = this.jobs.filter((j) => j.status === 'PENDING' && j.nextAttemptAt <= now).slice(0, limit);
    for (const j of due) {
      j.attempts += 1;
      j.nextAttemptAt = new Date(now.getTime() + lease);
    }
    return due.map((j) => ({ ...j }));
  };
  updateJob = async (id: string, data: any) => {
    const j = this.jobs.find((x) => x.id === id)!;
    Object.assign(j, data);
    return j;
  };
  findCredential = async () => this.credential;
  findOrder = async (id: string) => this.orders.find((o) => o.id === id) ?? null;
  addOrderEvent = async (onlineOrderId: string, kind: string, message: string) => void this.events.push({ onlineOrderId, kind, message });
  createNotification = async (n: unknown) => void this.notifications.push(n);
  expiredPauses = async (now: Date) => this.channels.filter((c) => c.pausedUntil && c.pausedUntil <= now);
  clearPause = async (_tx: unknown, id: string, until: Date) => {
    const c = this.channels.find((x) => x.id === id)!;
    if (!c.pausedUntil || c.pausedUntil.getTime() !== until.getTime()) return false;
    c.pausedUntil = null;
    return true;
  };
  list = async (where: any, take: number) =>
    this.jobs
      .filter((j) => j.outletId === where.outletId && (!where.channelId || j.channelId === where.channelId) && (!where.status || j.status === where.status) && (!where.createdAt || j.createdAt >= where.createdAt.gte))
      .slice(0, take);
  ordersByIds = async (ids: string[]) => this.orders.filter((o) => ids.includes(o.id));
  findJobInOutlet = async (id: string, outletId: string) => this.jobs.find((j) => j.id === id && j.outletId === outletId) ?? null;
  resetJob = async (_tx: unknown, id: string, now: Date) => Object.assign(this.jobs.find((j) => j.id === id)!, { status: 'PENDING', attempts: 0, nextAttemptAt: now, lastError: null });
  jobsByReference = async (tenantId: string, ref: string) => this.jobs.filter((j) => j.tenantId === tenantId && j.referenceId === ref);
  setJobOutcome = async (id: string, status: string, lastError: string | null, response: unknown) => {
    Object.assign(this.jobs.find((j) => j.id === id)!, { status, lastError, response });
  };
}

function setup(driver?: ChannelProviderDriver) {
  const repo = new FakeRepo();
  const realtime = { publish: jest.fn() };
  const audit = { record: jest.fn(async (_tx: unknown, e: unknown) => void repo.audits.push(e)) };
  const sync = new ChannelSyncService(repo as unknown as ChannelSyncRepository, audit as never, realtime as never);
  const mock = new MockChannelProvider();
  const up: ChannelProviderDriver =
    driver ??
    ({
      provider: 'URBANPIPER',
      pushOrderStatus: jest.fn(async (): Promise<SyncResult> => ({ ok: true })),
      publishMenu: jest.fn(async (): Promise<SyncResult> => ({ ok: true, referenceId: 'ref-1' })),
      toggleItems: jest.fn(async (): Promise<SyncResult> => ({ ok: true, referenceId: 'ref-2' })),
      toggleStore: jest.fn(async (): Promise<SyncResult> => ({ ok: true, referenceId: 'ref-3' })),
    } as ChannelProviderDriver);
  const registry = { driverFor: (p: string) => (p === 'MOCK' ? mock : p === 'URBANPIPER' ? up : null) };
  const worker = new ChannelSyncWorker(repo as unknown as ChannelSyncRepository, sync, registry as never);
  return { repo, sync, worker, realtime, audit, up };
}

const enqueue = (s: ReturnType<typeof setup>, over: any = {}) =>
  s.sync.enqueue({} as never, { channelId: 'c-swiggy', kind: 'ORDER_STATUS', payload: { status: 'Acknowledged', externalId: 'ext-1', prepMinutes: 25 }, ...over });

describe('backoff ladder', () => {
  it('is 10 s, 30 s, 2 m, 10 m, 30 m and then final', () => {
    expect(BACKOFF_MS).toEqual([10_000, 30_000, 120_000, 600_000, 1_800_000]);
    expect([1, 2, 3, 4, 5].map(backoffMs)).toEqual(BACKOFF_MS);
    expect(backoffMs(6)).toBeNull();
    expect(backoffMs(0)).toBeNull();
  });
});

describe('ChannelSyncService.enqueue', () => {
  it('takes tenant and outlet from the channel', async () => {
    const s = setup();
    const job = await enqueue(s, { channelId: 'c-up' });
    expect(job).toMatchObject({ tenantId: 't1', outletId: 'o1', channelId: 'c-up', kind: 'ORDER_STATUS', status: 'PENDING' });
  });
  it('uses the tenant and outlet it is given', async () => {
    const s = setup();
    const job = await enqueue(s, { channelId: 'unknown', tenantId: 'tx', outletId: 'ox' });
    expect(job).toMatchObject({ tenantId: 'tx', outletId: 'ox' });
  });
  it('404s an unknown channel', async () => {
    const s = setup();
    expect(await statusOf(enqueue(s, { channelId: 'nope' }))).toBe(404);
  });
});

describe('ChannelSyncWorker', () => {
  beforeEach(() => {
    process.env.CHANNEL_SECRET_KEY = KEY;
  });
  afterEach(() => {
    delete process.env.CHANNEL_SECRET_KEY;
  });

  it('Mock: status pushes are CONFIRMED, a menu publish stays SENT (callback kinds)', async () => {
    const s = setup();
    await enqueue(s);
    await enqueue(s, { kind: 'MENU_PUBLISH', payload: { storeRefId: 'MAIN', items: [], categories: [], optionGroups: [], options: [] } });
    const pass = await s.worker.runOnce(NOW);
    expect(pass).toMatchObject({ claimed: 2, confirmed: 1, sent: 1 });
    expect(s.repo.jobs[0]).toMatchObject({ status: 'CONFIRMED', attempts: 1 });
    expect(s.repo.jobs[1]).toMatchObject({ status: 'SENT' });
    expect(s.repo.jobs[1].referenceId).toMatch(/^mock-/);
  });

  it('does not touch jobs that are not due or not pending', async () => {
    const s = setup();
    const j = await enqueue(s);
    j.nextAttemptAt = new Date(NOW.getTime() + 1000);
    const done = await enqueue(s);
    done.status = 'CONFIRMED';
    expect(await s.worker.runOnce(NOW)).toMatchObject({ claimed: 0 });
  });

  it('claims with a lease so the next pass skips an in-flight job', async () => {
    const s = setup();
    const j = await enqueue(s);
    const claimed = await s.repo.claimDue(NOW, 20, CLAIM_LEASE_MS);
    expect(claimed).toHaveLength(1);
    expect(j.nextAttemptAt.getTime()).toBe(NOW.getTime() + CLAIM_LEASE_MS);
    expect(await s.repo.claimDue(NOW, 20, CLAIM_LEASE_MS)).toHaveLength(0);
  });

  it('an own-ordering (provider NONE) job is confirmed without a call', async () => {
    const s = setup();
    const j = await enqueue(s, { channelId: 'c-own' });
    expect(await s.worker.runOnce(NOW)).toMatchObject({ confirmed: 1 });
    expect(j.status).toBe('CONFIRMED');
    expect(j.response).toEqual({ skipped: 'NO_PROVIDER' });
  });

  it('retries with the backoff ladder and ends FAILED on the sixth failure, with an event, realtime and notification', async () => {
    const failing: ChannelProviderDriver = {
      provider: 'URBANPIPER',
      pushOrderStatus: async () => ({ ok: false, retry: true, error: 'HTTP 503' }),
      publishMenu: async () => ({ ok: true }),
      toggleItems: async () => ({ ok: true }),
      toggleStore: async () => ({ ok: true }),
    };
    const s = setup(failing);
    s.repo.credential = { username: 'acme', apiKeyEnc: encrypt('sekret'), bizId: 'b' };
    const j = await enqueue(s, { channelId: 'c-up', onlineOrderId: 'ord1' });

    let now = NOW;
    for (let attempt = 1; attempt <= 5; attempt++) {
      const pass = await s.worker.runOnce(now);
      expect(pass).toMatchObject({ claimed: 1, retried: 1 });
      expect(j).toMatchObject({ status: 'PENDING', attempts: attempt, lastError: 'HTTP 503' });
      expect(j.nextAttemptAt.getTime()).toBe(now.getTime() + BACKOFF_MS[attempt - 1]);
      // Not due one millisecond early.
      expect(await s.worker.runOnce(new Date(j.nextAttemptAt.getTime() - 1))).toMatchObject({ claimed: 0 });
      now = j.nextAttemptAt;
    }
    const last = await s.worker.runOnce(now);
    expect(last).toMatchObject({ failed: 1 });
    expect(j).toMatchObject({ status: 'FAILED', attempts: 6, lastError: 'HTTP 503' });
    expect(s.repo.events).toEqual([{ onlineOrderId: 'ord1', kind: 'SYNC_FAILED', message: 'ORDER_STATUS: HTTP 503' }]);
    expect(s.realtime.publish).toHaveBeenCalledTimes(1);
    expect(JSON.stringify(s.realtime.publish.mock.calls[0][0])).toContain('online.sync');
    expect(s.repo.notifications).toHaveLength(1);
  });

  it('a non-retryable error fails at once', async () => {
    const s = setup();
    s.repo.credential = { username: 'acme', apiKeyEnc: encrypt('sekret'), bizId: null };
    (s.up.pushOrderStatus as jest.Mock).mockResolvedValueOnce({ ok: false, retry: false, error: 'HTTP 400: bad' });
    const j = await enqueue(s, { channelId: 'c-up' });
    expect(await s.worker.runOnce(NOW)).toMatchObject({ failed: 1 });
    expect(j).toMatchObject({ status: 'FAILED', attempts: 1, lastError: 'HTTP 400: bad' });
  });

  it('UrbanPiper: decrypts the key for the driver and marks callback kinds SENT with the reference', async () => {
    const s = setup();
    s.repo.credential = { username: 'acme', apiKeyEnc: encrypt('sekret'), bizId: 'biz-1' };
    await s.sync.enqueue({} as never, { channelId: 'c-up', kind: 'ITEM_TOGGLE', payload: { storeRefId: 'MAIN', itemRefs: ['p1'], optionRefs: [], enable: false } });
    expect(await s.worker.runOnce(NOW)).toMatchObject({ sent: 1 });
    const call = (s.up.toggleItems as jest.Mock).mock.calls[0];
    expect(call[0].credentials).toEqual({ username: 'acme', apiKey: 'sekret', bizId: 'biz-1' });
    expect(call[1]).toEqual({ storeRefId: 'MAIN', itemRefs: ['p1'], optionRefs: [], enable: false });
    expect(s.repo.jobs[0]).toMatchObject({ status: 'SENT', referenceId: 'ref-2' });
  });

  it('UrbanPiper without credentials fails without calling the driver', async () => {
    const s = setup();
    const j = await enqueue(s, { channelId: 'c-up' });
    expect(await s.worker.runOnce(NOW)).toMatchObject({ failed: 1 });
    expect(j.lastError).toBe('UrbanPiper credentials are not set');
    expect(s.up.pushOrderStatus).not.toHaveBeenCalled();
  });

  it('an undecryptable key fails without calling the driver', async () => {
    const s = setup();
    s.repo.credential = { username: 'acme', apiKeyEnc: 'v1:bad:bad:bad', bizId: null };
    const j = await enqueue(s, { channelId: 'c-up' });
    await s.worker.runOnce(NOW);
    expect(j.status).toBe('FAILED');
    expect(j.lastError).toContain('cannot be decrypted');
  });

  it('ORDER_STATUS takes the external id from the order when the payload has none', async () => {
    const s = setup();
    s.repo.credential = { username: 'acme', apiKeyEnc: encrypt('sekret'), bizId: null };
    await s.sync.enqueue({} as never, { channelId: 'c-up', kind: 'ORDER_STATUS', onlineOrderId: 'ord1', payload: { new_status: 'Cancelled', reason_code: 'store_busy' } });
    await s.worker.runOnce(NOW);
    expect(s.up.pushOrderStatus).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ externalId: 'ext-1', status: 'Cancelled', reasonCode: 'store_busy' }));
  });

  it('an unusable ORDER_STATUS payload fails', async () => {
    const s = setup();
    const j = await enqueue(s, { payload: { status: 'Bogus' } });
    await s.worker.runOnce(NOW);
    expect(j).toMatchObject({ status: 'FAILED', lastError: 'Invalid ORDER_STATUS payload' });
  });

  it('publishes a menu at most once per 5 s per tenant (the second waits, no attempt used)', async () => {
    const s = setup();
    const payload = { storeRefId: 'MAIN', items: [], categories: [], optionGroups: [], options: [] };
    const a = await enqueue(s, { kind: 'MENU_PUBLISH', payload });
    await s.worker.runOnce(NOW);
    expect(a.status).toBe('SENT');
    const b = await enqueue(s, { kind: 'MENU_PUBLISH', payload });
    const t1 = new Date(NOW.getTime() + 1000);
    expect(await s.worker.runOnce(t1)).toMatchObject({ deferred: 1 });
    expect(b).toMatchObject({ status: 'PENDING', attempts: 0 });
    expect(b.nextAttemptAt.getTime()).toBe(NOW.getTime() + 5000);
    expect(await s.worker.runOnce(new Date(NOW.getTime() + 5000))).toMatchObject({ sent: 1 });
    expect(b.status).toBe('SENT');
  });

  it('tick skips while a pass is running', async () => {
    const s = setup();
    const first = s.worker.tick(NOW);
    expect(await s.worker.tick(NOW)).toBeNull();
    await first;
  });

  it('one crashing job does not stop the batch', async () => {
    const s = setup();
    await enqueue(s, { channelId: 'c-up' });
    await enqueue(s);
    const find = s.repo.findChannel;
    let n = 0;
    s.repo.findChannel = async (id: string) => {
      if (n++ === 0) throw new Error('db down');
      return find(id);
    };
    const pass = await s.worker.runOnce(NOW);
    expect(pass).toMatchObject({ claimed: 2, confirmed: 1 });
  });
});

describe('store pause expiry', () => {
  it('clears the pause and queues store-on for aggregator channels', async () => {
    const s = setup();
    s.repo.channels[0].pausedUntil = new Date(NOW.getTime() - 1000);
    s.repo.channels[2].pausedUntil = new Date(NOW.getTime() - 1000); // OWN: cleared, nothing queued
    s.repo.channels[1].pausedUntil = new Date(NOW.getTime() + 60_000); // still paused
    const pass = await s.worker.runOnce(NOW);
    expect(pass.resumed).toBe(2);
    expect(s.repo.channels[0].pausedUntil).toBeNull();
    expect(s.repo.channels[1].pausedUntil).not.toBeNull();
    const toggles = s.repo.jobs.filter((j) => j.kind === 'STORE_TOGGLE');
    expect(toggles).toHaveLength(1);
    expect(toggles[0]).toMatchObject({ channelId: 'c-swiggy', payload: { storeRefId: 'MAIN', enable: true } });
    // The queued job is sent in the same pass' next tick.
    await s.worker.runOnce(NOW);
    expect(toggles[0].status).toBe('SENT');
  });
});

describe('sync log, retry, callbacks', () => {
  it('lists the outlet jobs with the order number', async () => {
    const s = setup();
    await enqueue(s, { onlineOrderId: 'ord1' });
    const other = await enqueue(s, { channelId: 'c-up' });
    other.outletId = 'o2';
    const res = await s.sync.list(auth, { channelId: 'c-swiggy' });
    expect(res.data).toHaveLength(1);
    expect(res.data[0]).toMatchObject({ kind: 'ORDER_STATUS', status: 'PENDING', attempts: 0, lastError: null, onlineOrder: { id: 'ord1', displayNumber: 'SWG-4821' } });
    expect((await s.sync.list(auth, {})).data).toHaveLength(1);
    expect((await s.sync.list(auth, { status: 'FAILED' })).data).toHaveLength(0);
    expect(await statusOf(s.sync.list(auth, { from: 'nonsense' }))).toBe(400);
  });

  it('retries only FAILED jobs, from a fresh ladder', async () => {
    const s = setup();
    const j = await enqueue(s);
    expect(await statusOf(s.sync.retry(j.id, auth))).toBe(409);
    Object.assign(j, { status: 'FAILED', attempts: 6, lastError: 'x' });
    expect(await s.sync.retry(j.id, auth)).toEqual({ id: j.id, status: 'PENDING' });
    expect(j).toMatchObject({ attempts: 0, lastError: null });
    expect(s.audit.record).toHaveBeenCalledTimes(1);
    expect(await statusOf(s.sync.retry('nope', auth))).toBe(404);
  });

  it('callbacks confirm or fail jobs by reference id and keep the platform messages', async () => {
    const s = setup();
    const ok = await enqueue(s, { kind: 'MENU_PUBLISH', payload: {} });
    const bad = await enqueue(s, { kind: 'ITEM_TOGGLE', payload: {} });
    Object.assign(ok, { status: 'SENT', referenceId: 'r1' });
    Object.assign(bad, { status: 'SENT', referenceId: 'r2' });
    const body = { reference_id: 'r1', platforms: [{ name: 'swiggy', status: 'ok' }] };
    expect(await s.sync.applyCallback('t1', 'r1', true, null, body)).toBe(1);
    expect(ok).toMatchObject({ status: 'CONFIRMED', response: body });
    expect(await s.sync.applyCallback('t1', 'r2', false, 'item missing image', { reference_id: 'r2' })).toBe(1);
    expect(bad).toMatchObject({ status: 'FAILED', lastError: 'item missing image' });
    expect(s.repo.notifications).toHaveLength(1);
    expect(await s.sync.applyCallback('t1', 'unknown', true, null, {})).toBe(0);
    expect(await s.sync.applyCallback('other-tenant', 'r1', true, null, {})).toBe(0);
  });
});
