import { Prisma } from '@prisma/client';
import { decrypt } from '../../../common/crypto/secret-box';
import { validateHours, validatePincodes } from './channel-rules';
import { ChannelsRepository } from './channels.repository';
import { ChannelsService, toChannelView } from './channels.service';
import { CredentialsService, parseProviderSlug, webhookUrlFor } from './credentials.service';

const D = (v: string | number) => new Prisma.Decimal(v);
const NOW = new Date('2026-12-20T10:00:00.000Z');
const auth: any = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} };

const row = (over: any = {}): any => ({
  id: 'c1', tenantId: 't1', outletId: 'o1', kind: 'SWIGGY', provider: 'MOCK', enabled: false, storeRefId: 'MAIN', autoAccept: false, autoAcceptUserId: null,
  acceptWithinSec: 180, prepMinutes: 20, autoReadyOnBump: true, priceMarkupPercent: D(0), priceRounding: 'NONE', hours: null, pausedUntil: null,
  pickupEnabled: true, deliveryEnabled: false, deliveryPincodes: [], deliveryFee: D(0), freeDeliveryAbove: null, minOrder: D(0), packagingCharge: D(0),
  deliveryMinutes: 30, scheduleDays: 0, lastMenuPublishAt: null, createdAt: NOW, updatedAt: NOW, ...over,
});

const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details };
  }
  throw new Error('expected the call to fail');
};

class FakeRepo {
  channels: any[] = [row(), row({ id: 'c-own', kind: 'OWN', provider: 'NONE', storeRefId: null, deliveryEnabled: true })];
  users = new Set(['u-cashier']);
  updates: any[] = [];
  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  list = async (outletId: string) => this.channels.filter((c) => c.outletId === outletId);
  findInOutlet = async (id: string, outletId: string) => this.channels.find((c) => c.id === id && c.outletId === outletId) ?? null;
  findByKind = async (outletId: string, kind: string) => this.channels.find((c) => c.outletId === outletId && c.kind === kind) ?? null;
  outletCode = async () => ({ code: 'MAIN' });
  userInOutlet = async (_t: string, userId: string) => (this.users.has(userId) ? { userId } : null);
  create = async (_tx: unknown, data: any) => {
    const created = row({ ...data, id: `new${this.channels.length}` });
    this.channels.push(created);
    return created;
  };
  update = async (_tx: unknown, id: string, data: any) => {
    this.updates.push(data);
    if (data.hours === Prisma.DbNull) data = { ...data, hours: null };
    const c = this.channels.find((x) => x.id === id)!;
    Object.assign(c, data);
    return c;
  };
}

function setup() {
  const repo = new FakeRepo();
  const sync = { enqueue: jest.fn(async () => ({ id: 'job1' })) };
  const audit = { record: jest.fn(async () => undefined) };
  const realtime = { publish: jest.fn() };
  const svc = new ChannelsService(repo as unknown as ChannelsRepository, sync as never, audit as never, realtime as never);
  return { repo, svc, sync, audit, realtime };
}

describe('channel rules', () => {
  it('accepts valid hours, including past midnight, and null', () => {
    expect(validateHours([{ day: 0, open: '11:00', close: '23:30' }, { day: 5, open: '18:00', close: '02:00' }])).toHaveLength(2);
    expect(validateHours(null)).toBeNull();
    expect(validateHours([])).toEqual([]);
  });

  it.each([
    ['not a list', 'x'],
    ['bad day', [{ day: 7, open: '11:00', close: '12:00' }]],
    ['fractional day', [{ day: 1.5, open: '11:00', close: '12:00' }]],
    ['bad time', [{ day: 1, open: '25:00', close: '12:00' }]],
    ['missing close', [{ day: 1, open: '11:00' }]],
    ['not an object', [null]],
    ['too many', Array.from({ length: 71 }, () => ({ day: 1, open: '10:00', close: '11:00' }))],
  ])('refuses hours that are %s', async (_name, value) => {
    let code: string | undefined;
    try {
      validateHours(value);
    } catch (e) {
      code = (e as any).getResponse().code;
    }
    expect(code).toBe('HOURS_INVALID');
  });

  it('pincodes are 6 digits and de-duplicated', () => {
    expect(validatePincodes(['641002', '641004', '641002'])).toEqual(['641002', '641004']);
    expect(() => validatePincodes(['64100'])).toThrow();
    expect(() => validatePincodes(['64100a'])).toThrow();
  });
});

describe('ChannelsService', () => {
  it('lists the outlet channels with money as strings and no credentials', async () => {
    const { svc, repo } = setup();
    repo.channels[0].priceMarkupPercent = D(10);
    repo.channels[1].deliveryFee = D(40);
    repo.channels[1].freeDeliveryAbove = D(1000);
    const { data } = await svc.list(auth);
    expect(data).toHaveLength(2);
    expect(data[0]).toMatchObject({ id: 'c1', kind: 'SWIGGY', priceMarkupPercent: '10.00', deliveryFee: '0.00', freeDeliveryAbove: null, paused: false, pausedUntil: null });
    expect(data[1]).toMatchObject({ deliveryFee: '40.00', freeDeliveryAbove: '1000.00' });
    const json = JSON.stringify(data);
    expect(json).not.toMatch(/apiKey|webhookToken|password/i);
    expect(Object.keys(data[0]).sort()).toEqual(
      [
        'id', 'outletId', 'kind', 'provider', 'enabled', 'storeRefId', 'autoAccept', 'autoAcceptUserId', 'acceptWithinSec', 'prepMinutes', 'autoReadyOnBump',
        'priceMarkupPercent', 'priceRounding', 'hours', 'pausedUntil', 'paused', 'pickupEnabled', 'deliveryEnabled', 'deliveryPincodes', 'deliveryFee',
        'freeDeliveryAbove', 'minOrder', 'packagingCharge', 'deliveryMinutes', 'scheduleDays', 'lastMenuPublishAt', 'createdAt', 'updatedAt',
      ].sort(),
    );
  });

  it('status is a slim view for the POS board', async () => {
    const { svc, repo } = setup();
    repo.channels[0].pausedUntil = new Date(Date.now() + 60_000);
    const { data } = await svc.status(auth);
    expect(data[0]).toEqual({ id: 'c1', kind: 'SWIGGY', provider: 'MOCK', enabled: false, paused: true, pausedUntil: repo.channels[0].pausedUntil.toISOString() });
  });

  it('an elapsed pausedUntil is not paused', () => {
    expect(toChannelView(row({ pausedUntil: new Date(NOW.getTime() - 1) }), NOW).paused).toBe(false);
    expect(toChannelView(row({ pausedUntil: new Date(NOW.getTime() + 1) }), NOW).paused).toBe(true);
  });

  describe('create', () => {
    it('creates a disabled channel with the outlet code as store id; own ordering has none', async () => {
      const { svc, repo } = setup();
      repo.channels = [];
      const z = await svc.create({ kind: 'ZOMATO', provider: 'URBANPIPER' }, auth);
      expect(z).toMatchObject({ kind: 'ZOMATO', provider: 'URBANPIPER', enabled: false, storeRefId: 'MAIN' });
      const o = await svc.create({ kind: 'OWN', provider: 'NONE' }, auth);
      expect(o).toMatchObject({ kind: 'OWN', storeRefId: null });
    });
    it('409s a second channel of the same kind', async () => {
      const { svc } = setup();
      expect(await codeOf(svc.create({ kind: 'SWIGGY', provider: 'MOCK' }, auth))).toMatchObject({ status: 409, code: 'CHANNEL_EXISTS' });
    });
    it('checks the provider fits the kind', async () => {
      const { svc, repo } = setup();
      repo.channels = [];
      expect((await codeOf(svc.create({ kind: 'SWIGGY', provider: 'NONE' }, auth))).code).toBe('PROVIDER_INVALID');
      expect((await codeOf(svc.create({ kind: 'OWN', provider: 'MOCK' }, auth))).code).toBe('PROVIDER_INVALID');
    });
  });

  describe('update', () => {
    it('applies the exit-test Swiggy settings', async () => {
      const { svc, audit, realtime } = setup();
      const v = await svc.update('c1', { enabled: true, priceMarkupPercent: 10, priceRounding: 'NEAREST_5', autoAccept: false, acceptWithinSec: 180, prepMinutes: 20 }, auth);
      expect(v).toMatchObject({ enabled: true, priceMarkupPercent: '10.00', priceRounding: 'NEAREST_5', acceptWithinSec: 180, prepMinutes: 20 });
      expect(audit.record).toHaveBeenCalledTimes(1);
      expect(realtime.publish).toHaveBeenCalledTimes(1);
    });

    it('applies the exit-test own-ordering settings', async () => {
      const { svc } = setup();
      const v = await svc.update(
        'c-own',
        { pickupEnabled: true, deliveryEnabled: true, deliveryPincodes: ['641002', '641004'], deliveryFee: 40, freeDeliveryAbove: 1000, minOrder: 200, packagingCharge: 20, prepMinutes: 20, deliveryMinutes: 30, hours: [{ day: 1, open: '11:00', close: '23:30' }] },
        auth,
      );
      expect(v).toMatchObject({ deliveryPincodes: ['641002', '641004'], deliveryFee: '40.00', freeDeliveryAbove: '1000.00', minOrder: '200.00', packagingCharge: '20.00', deliveryMinutes: 30 });
      expect(v.hours).toEqual([{ day: 1, open: '11:00', close: '23:30' }]);
      expect((await svc.update('c-own', { freeDeliveryAbove: null, hours: null }, auth))).toMatchObject({ freeDeliveryAbove: null, hours: null });
    });

    it('needs a user when auto-accept is on', async () => {
      const { svc } = setup();
      expect((await codeOf(svc.update('c1', { autoAccept: true }, auth))).code).toBe('AUTO_ACCEPT_USER_REQUIRED');
      expect((await codeOf(svc.update('c1', { autoAccept: true, autoAcceptUserId: null }, auth))).code).toBe('AUTO_ACCEPT_USER_REQUIRED');
      expect((await svc.update('c1', { autoAccept: true, autoAcceptUserId: 'u-cashier' }, auth)).autoAccept).toBe(true);
      // The user stays once set; turning the user off while auto-accept is on is refused.
      expect((await codeOf(svc.update('c1', { autoAcceptUserId: null }, auth))).code).toBe('AUTO_ACCEPT_USER_REQUIRED');
      expect((await svc.update('c1', { autoAccept: false }, auth)).autoAccept).toBe(false);
    });

    it('refuses a user who is not in the outlet', async () => {
      const { svc } = setup();
      expect((await codeOf(svc.update('c1', { autoAcceptUserId: 'stranger' }, auth))).code).toBe('USER_NOT_FOUND');
    });

    it('validates hours and pincodes', async () => {
      const { svc } = setup();
      expect((await codeOf(svc.update('c-own', { hours: [{ day: 9, open: '11:00', close: '12:00' }] }, auth))).code).toBe('HOURS_INVALID');
      expect((await codeOf(svc.update('c-own', { deliveryPincodes: ['6410'] }, auth))).code).toBe('PINCODE_INVALID');
    });

    it('refuses own-only fields on Swiggy and Zomato', async () => {
      const { svc } = setup();
      for (const dto of [{ deliveryFee: 10 }, { pickupEnabled: false }, { deliveryPincodes: ['641002'] }, { minOrder: 5 }, { packagingCharge: 1 }, { scheduleDays: 2 }, { deliveryMinutes: 20 }, { deliveryEnabled: true }, { freeDeliveryAbove: 5 }]) {
        expect(await codeOf(svc.update('c1', dto, auth))).toMatchObject({ status: 400, code: 'FIELD_NOT_FOR_CHANNEL' });
      }
    });

    it('checks the provider against the kind and 404s unknown or foreign channels', async () => {
      const { svc } = setup();
      expect((await codeOf(svc.update('c1', { provider: 'NONE' }, auth))).code).toBe('PROVIDER_INVALID');
      expect((await svc.update('c1', { provider: 'URBANPIPER' }, auth)).provider).toBe('URBANPIPER');
      expect((await codeOf(svc.update('nope', {}, auth))).code).toBe('CHANNEL_NOT_FOUND');
      expect((await codeOf(svc.update('c1', {}, { ...auth, outletId: 'o2' }))).code).toBe('CHANNEL_NOT_FOUND');
    });
  });

  describe('pause and resume', () => {
    it('pause sets pausedUntil and queues a store-off job for an aggregator', async () => {
      const { svc, sync, repo } = setup();
      const v = await svc.pause('c1', { minutes: 30 }, auth, NOW);
      expect(repo.channels[0].pausedUntil).toEqual(new Date(NOW.getTime() + 30 * 60_000));
      expect(v).toMatchObject({ paused: true, pausedUntil: '2026-12-20T10:30:00.000Z' });
      expect(sync.enqueue).toHaveBeenCalledWith(expect.anything(), { channelId: 'c1', kind: 'STORE_TOGGLE', payload: { storeRefId: 'MAIN', enable: false }, tenantId: 't1', outletId: 'o1' });
    });

    it('pausing own ordering queues nothing', async () => {
      const { svc, sync, repo } = setup();
      await svc.pause('c-own', { minutes: 15 }, auth, NOW);
      expect(repo.channels[1].pausedUntil).not.toBeNull();
      expect(sync.enqueue).not.toHaveBeenCalled();
    });

    it('resume clears the pause and queues store-on; resuming an unpaused channel queues nothing', async () => {
      const { svc, sync, repo } = setup();
      await svc.pause('c1', { minutes: 30 }, auth, NOW);
      sync.enqueue.mockClear();
      const v = await svc.resume('c1', auth);
      expect(v).toMatchObject({ paused: false, pausedUntil: null });
      expect(repo.channels[0].pausedUntil).toBeNull();
      expect(sync.enqueue).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ kind: 'STORE_TOGGLE', payload: { storeRefId: 'MAIN', enable: true } }));
      sync.enqueue.mockClear();
      await svc.resume('c1', auth);
      expect(sync.enqueue).not.toHaveBeenCalled();
    });

    it('a channel with no provider driver queues nothing even for Swiggy', async () => {
      const { svc, sync, repo } = setup();
      repo.channels[0].provider = 'NONE';
      await svc.pause('c1', { minutes: 5 }, auth, NOW);
      expect(sync.enqueue).not.toHaveBeenCalled();
    });
  });
});

describe('CredentialsService', () => {
  const KEY = 'ab'.repeat(32);
  class FakeCredRepo {
    rows: any[] = [];
    getOrCreateCredential = async (tenantId: string, provider: string, webhookToken: string) => {
      let r = this.rows.find((x) => x.tenantId === tenantId && x.provider === provider);
      if (!r) {
        r = { id: `cr${this.rows.length + 1}`, tenantId, provider, username: null, apiKeyEnc: null, bizId: null, webhookToken };
        this.rows.push(r);
      }
      return r;
    };
    updateCredential = async (id: string, data: any) => Object.assign(this.rows.find((x) => x.id === id)!, data);
  }
  const make = () => {
    const repo = new FakeCredRepo();
    return { repo, svc: new CredentialsService(repo as unknown as ChannelsRepository) };
  };
  beforeEach(() => {
    process.env.CHANNEL_SECRET_KEY = KEY;
    process.env.PUBLIC_API_URL = 'https://api.example.com/api/v1/';
  });
  afterEach(() => {
    delete process.env.CHANNEL_SECRET_KEY;
    delete process.env.PUBLIC_API_URL;
  });

  it('GET creates the row with a 64-hex token and returns the webhook URL', async () => {
    const { svc } = make();
    const v = await svc.get('urbanpiper', auth);
    expect(v).toMatchObject({ provider: 'URBANPIPER', username: null, bizId: null, hasApiKey: false });
    expect(v.webhookUrl).toMatch(/^https:\/\/api\.example\.com\/api\/v1\/webhooks\/channels\/urbanpiper\/[0-9a-f]{64}$/);
    expect((await svc.get('urbanpiper', auth)).webhookUrl).toBe(v.webhookUrl);
  });

  it('PUT encrypts the API key, never returns it, and keeps it when omitted', async () => {
    const { svc, repo } = make();
    const v = await svc.put('urbanpiper', { username: ' acme ', apiKey: 'sekret-key', bizId: '1234' }, auth);
    expect(v).toMatchObject({ username: 'acme', bizId: '1234', hasApiKey: true });
    expect(JSON.stringify(v)).not.toContain('sekret');
    const stored = repo.rows[0].apiKeyEnc as string;
    expect(stored).toMatch(/^v1:/);
    expect(stored).not.toContain('sekret-key');
    expect(decrypt(stored)).toBe('sekret-key');
    const again = await svc.put('urbanpiper', { username: 'acme2' }, auth);
    expect(again).toMatchObject({ username: 'acme2', bizId: '1234', hasApiKey: true });
    expect(repo.rows[0].apiKeyEnc).toBe(stored);
    expect((await svc.put('urbanpiper', { username: 'acme2', bizId: null }, auth)).bizId).toBeNull();
  });

  it('PUT with an API key is 503 SECRET_KEY_MISSING without CHANNEL_SECRET_KEY; without a key it still works', async () => {
    delete process.env.CHANNEL_SECRET_KEY;
    const { svc } = make();
    expect(await codeOf(svc.put('urbanpiper', { username: 'a', apiKey: 'k' }, auth))).toMatchObject({ status: 503, code: 'SECRET_KEY_MISSING' });
    expect(await svc.put('urbanpiper', { username: 'a' }, auth)).toMatchObject({ username: 'a', hasApiKey: false });
  });

  it('rotating the webhook gives a new token', async () => {
    const { svc } = make();
    const before = (await svc.get('urbanpiper', auth)).webhookUrl;
    const after = (await svc.rotateWebhook('urbanpiper', auth)).webhookUrl;
    expect(after).not.toBe(before);
    expect((await svc.get('urbanpiper', auth)).webhookUrl).toBe(after);
  });

  it('only knows urbanpiper', async () => {
    const { svc } = make();
    expect((await codeOf(svc.get('swiggy', auth))).code).toBe('PROVIDER_INVALID');
    expect(parseProviderSlug('UrbanPiper')).toBe('URBANPIPER');
    expect(webhookUrlFor('URBANPIPER', 'abc', {})).toBe('http://localhost:3000/api/v1/webhooks/channels/urbanpiper/abc');
  });
});
