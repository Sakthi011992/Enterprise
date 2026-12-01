import { QueueHooks } from './queue-hooks';
import { QueueService } from './queue.service';
import { auth, cfg, codeOf, entry, FakeQueueRepo, NOW } from './queue-test-kit';

beforeAll(() => {
  // Only Date is faked: promises and timers keep working.
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

function setup(config = cfg()) {
  const repo = new FakeQueueRepo();
  repo.tables = [
    { id: 'r5', name: 'R5', seats: 2, areaId: 'a-roof', status: 'FREE' },
    { id: 'b2', name: 'B2', seats: 6, areaId: 'a-in', status: 'FREE' },
    { id: 'i1', name: 'I1', seats: 4, areaId: 'a-in', status: 'OCCUPIED' },
  ];
  const state = { cfg: config, claim: 1, table: true };
  const configSvc: any = { get: jest.fn(async () => state.cfg) };
  const messaging: any = { enqueue: jest.fn(async () => undefined) };
  const tabs: any = { moveToTable: jest.fn(async () => ({})) };
  const ordersRepo: any = {
    findTable: jest.fn(async (_tx: unknown, id: string) => (state.table ? repo.tables.find((t) => t.id === id) ?? null : null)),
    claimTable: jest.fn(async () => state.claim),
    updateOrder: jest.fn(async () => ({})),
  };
  const print: any = { queueQueueToken: jest.fn(async () => ({ id: 'job1' })) };
  const realtime: any = { publish: jest.fn() };
  const hooks = new QueueHooks();
  const svc = new QueueService(repo as any, configSvc, messaging, tabs, ordersRepo, print, realtime, hooks);
  const kinds = () => messaging.enqueue.mock.calls.map((c: any[]) => c[2]);
  const events = () => realtime.publish.mock.calls.flatMap((c: any[]) => c[0]);
  return { svc, repo, state, messaging, tabs, ordersRepo, print, realtime, hooks, kinds, events };
}

const create = (svc: QueueService, over: any = {}) =>
  svc.create({ guestName: 'Priya Menon', phone: '98765 43210', partySize: 2, whatsappConsent: true, ...over }, auth);

describe('QueueService.create: token numbering', () => {
  it('starts at W-001 and sends TOKEN_CREATED with position and ETA', async () => {
    const { svc, messaging, repo } = setup();
    const view = await create(svc);
    expect(view.token).toBe('W-001');
    expect(view.position).toBe(1);
    expect(view.etaMinutes).toBe(10); // (0 ahead + 1) x 8 min, rounded up to 10
    expect(view.phoneMasked).toBe('98••••••10');
    expect(repo.entries[0].phoneE164).toBe('+919876543210');
    expect(repo.entries[0].publicToken).toHaveLength(32);
    expect(messaging.enqueue).toHaveBeenCalledTimes(1);
    expect(messaging.enqueue.mock.calls[0][2]).toBe('TOKEN_CREATED');
    expect(messaging.enqueue.mock.calls[0][3]).toMatchObject({ token: 'W-001', position: '1', eta: '10', outlet: 'Pegs & Bottles', grace: '10' });
  });

  it('takes the highest token of the day plus one, so gaps never clash', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ token: 'W-001', status: 'SEATED', seatedAt: NOW }), entry({ token: 'W-007', status: 'CANCELLED' })];
    expect((await create(svc, { phone: undefined, whatsappConsent: false })).token).toBe('W-008');
  });

  it('retries the whole transaction when another create took the token, then succeeds', async () => {
    const { svc, repo } = setup();
    repo.clashes = 2;
    const view = await create(svc);
    expect(repo.createCalls).toBe(3);
    expect(view.token).toBe('W-001');
  });

  it('gives up with QUEUE_TOKEN_CONFLICT after 3 attempts', async () => {
    const { svc, repo } = setup();
    repo.clashes = 5;
    const err = await codeOf(create(svc));
    expect(err).toMatchObject({ status: 409, code: 'QUEUE_TOKEN_CONFLICT' });
    expect(repo.createCalls).toBe(3);
  });

  it('does not retry other database errors', async () => {
    const { svc, repo } = setup();
    repo.createEntry = async () => {
      throw new Error('connection lost');
    };
    await expect(create(svc)).rejects.toThrow('connection lost');
  });

  it('publishes queue.updated after the commit', async () => {
    const { svc, events } = setup();
    const view = await create(svc);
    expect(events()).toEqual([expect.objectContaining({ event: 'queue.updated', payload: { entryId: expect.any(String), status: 'WAITING' }, outletId: 'o1' })]);
    expect(view.status).toBe('WAITING');
  });
});

describe('QueueService.create: validation and consent', () => {
  it('requires a name', async () => {
    const { svc } = setup();
    expect(await codeOf(create(svc, { guestName: '   ' }))).toMatchObject({ status: 400, code: 'GUEST_NAME_REQUIRED' });
  });

  it('rejects a phone that is not a number', async () => {
    const { svc } = setup();
    expect(await codeOf(create(svc, { phone: '12345678' }))).toMatchObject({ status: 400, code: 'PHONE_INVALID' });
  });

  it('refuses a phone without consent while WhatsApp is on', async () => {
    const { svc, repo } = setup();
    expect(await codeOf(create(svc, { whatsappConsent: false }))).toMatchObject({ status: 400, code: 'CONSENT_REQUIRED' });
    expect(repo.entries).toHaveLength(0);
  });

  it('allows no phone and no consent (paper token): nothing stored, nothing queued', async () => {
    const { svc, repo, messaging } = setup();
    const view = await create(svc, { phone: undefined, whatsappConsent: false });
    expect(view.phoneMasked).toBeNull();
    expect(view.whatsappConsent).toBe(false);
    expect(repo.entries[0].phoneE164).toBeNull();
    expect(repo.entries[0].phoneHash).toBeNull();
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });

  it('keeps no phone when consent is off and WhatsApp is disabled for the outlet', async () => {
    const { svc, repo } = setup(cfg({ whatsapp: { enabled: false } }));
    await create(svc, { whatsappConsent: false });
    expect(repo.entries[0].phoneE164).toBeNull();
  });

  it('checks the preferred area', async () => {
    const { svc } = setup();
    expect(await codeOf(create(svc, { areaId: 'nope' }))).toMatchObject({ status: 404, code: 'AREA_NOT_FOUND' });
  });

  it('stores the preferred area and returns it', async () => {
    const { svc } = setup();
    expect((await create(svc, { areaId: 'a-roof' })).area).toEqual({ id: 'a-roof', name: 'Rooftop' });
  });

  it('refuses when the queue is turned off', async () => {
    const { svc } = setup(cfg({ enabled: false }));
    expect(await codeOf(create(svc))).toMatchObject({ code: 'QUEUE_DISABLED' });
  });

  it('still works while the queue is paused (pause blocks self join only)', async () => {
    const { svc } = setup(cfg({ paused: true }));
    expect((await create(svc)).status).toBe('WAITING');
  });
});

describe('QueueService: position and ETA', () => {
  it('counts position within the party group among active entries', async () => {
    const { svc, repo } = setup();
    const t = (m: number) => new Date(NOW.getTime() - m * 60_000);
    repo.entries = [
      entry({ id: 'a1', partySize: 2, createdAt: t(30) }),
      entry({ id: 'c1', partySize: 6, createdAt: t(25) }),
      entry({ id: 'a2', partySize: 1, status: 'CALLED', createdAt: t(20) }),
      entry({ id: 'a3', partySize: 2, status: 'SEATED', seatedAt: t(5), closedAt: t(5), createdAt: t(15) }),
      entry({ id: 'a4', partySize: 2, status: 'ON_HOLD', createdAt: t(10) }),
      entry({ id: 'a5', partySize: 2, createdAt: t(5) }),
    ];
    const { data } = await svc.list({}, auth);
    const by = Object.fromEntries(data.map((v) => [v.id, v]));
    expect(by.a1.position).toBe(1);
    expect(by.c1.position).toBe(1); // a party of 6 does not wait behind parties of 2
    expect(by.a2.position).toBe(2);
    expect(by.a4.position).toBe(3);
    expect(by.a5.position).toBe(4);
    expect(by.a3.position).toBeNull(); // closed
    expect(by.a5.etaMinutes).toBe(35); // (3 ahead + 1) x 8 = 32, rounded up to 35
    expect(by.a4.etaMinutes).toBeNull(); // ON_HOLD has no ETA
    expect(by.a2.etaMinutes).toBeNull(); // CALLED has no ETA
  });

  it('uses the recent seating interval of the group once there are 3 seatings', async () => {
    const { svc, repo } = setup();
    const t = (m: number) => new Date(NOW.getTime() - m * 60_000);
    repo.seatings = [{ partySize: 2, seatedAt: t(60) }, { partySize: 2, seatedAt: t(40) }, { partySize: 1, seatedAt: t(20) }];
    repo.entries = [entry({ partySize: 2 }), entry({ partySize: 2 })];
    const view = await create(svc);
    expect(view.etaMinutes).toBe(60); // rate 20 min, (2 ahead + 1) x 20
    expect(view.quotedMinutes).toBe(60);
  });

  it('floors waitedMinutes and uses closedAt for closed entries', async () => {
    const { svc, repo } = setup();
    repo.entries = [
      entry({ id: 'w', createdAt: new Date(NOW.getTime() - 22.9 * 60_000) }),
      entry({ id: 's', status: 'SEATED', createdAt: new Date(NOW.getTime() - 40 * 60_000), seatedAt: new Date(NOW.getTime() - 10 * 60_000), closedAt: new Date(NOW.getTime() - 10 * 60_000) }),
    ];
    const { data } = await svc.list({}, auth);
    expect(data.find((v) => v.id === 'w')!.waitedMinutes).toBe(22);
    expect(data.find((v) => v.id === 's')!.waitedMinutes).toBe(30);
  });
});

describe('QueueService.list', () => {
  it('lists active oldest first, then closed latest first, and filters by status and group', async () => {
    const { svc, repo } = setup();
    const t = (m: number) => new Date(NOW.getTime() - m * 60_000);
    repo.entries = [
      entry({ id: 'x1', createdAt: t(50), status: 'SEATED', seatedAt: t(20), closedAt: t(20) }),
      entry({ id: 'x2', createdAt: t(45), status: 'NO_SHOW', closedAt: t(5) }),
      entry({ id: 'w2', createdAt: t(30), partySize: 4 }),
      entry({ id: 'w1', createdAt: t(40), partySize: 2, status: 'CALLED' }),
    ];
    expect((await svc.list({}, auth)).data.map((v) => v.id)).toEqual(['w1', 'w2', 'x2', 'x1']);
    expect((await svc.list({ status: 'active' }, auth)).data.map((v) => v.id)).toEqual(['w1', 'w2']);
    expect((await svc.list({ status: 'called' }, auth)).data.map((v) => v.id)).toEqual(['w1']);
    expect((await svc.list({ status: 'seated' }, auth)).data.map((v) => v.id)).toEqual(['x1']);
    expect((await svc.list({ status: 'closed' }, auth)).data.map((v) => v.id)).toEqual(['x2']);
    expect((await svc.list({ group: 'B' }, auth)).data.map((v) => v.id)).toEqual(['w2']);
  });

  it('never leaks the full phone number', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry()];
    const [v] = (await svc.list({}, auth)).data;
    expect(JSON.stringify(v)).not.toContain('9876543210');
  });
});

describe('QueueService: status transitions', () => {
  it.each(['WAITING', 'ON_HOLD', 'CALLED'] as const)('call is allowed from %s', async (from) => {
    const { svc, repo, kinds } = setup();
    repo.entries = [entry({ id: 'e', status: from, callCount: from === 'CALLED' ? 1 : 0 })];
    const v = await svc.call('e', auth);
    expect(v.status).toBe('CALLED');
    expect(v.callCount).toBe(from === 'CALLED' ? 2 : 1);
    expect(v.graceUntil).toBe(new Date(NOW.getTime() + 10 * 60_000).toISOString());
    expect(kinds()).toEqual(['CALLED']);
  });

  it.each(['SEATED', 'CANCELLED', 'NO_SHOW'] as const)('call is refused from %s with QUEUE_BAD_STATUS', async (from) => {
    const { svc, repo, messaging } = setup();
    repo.entries = [entry({ id: 'e', status: from })];
    expect(await codeOf(svc.call('e', auth))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });

  it('a re-call resets the grace period, the extension and the host alert', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: 'CALLED', callCount: 1, calledAt: new Date(NOW.getTime() - 12 * 60_000), graceUntil: new Date(NOW.getTime() - 2 * 60_000), graceExtended: true, graceAlertedAt: new Date(NOW.getTime() - 60_000) })];
    const v = await svc.call('e', auth);
    expect(v.graceOver).toBe(false);
    expect(v.graceExtended).toBe(false);
    expect(repo.entries[0].graceAlertedAt).toBeNull();
    expect(v.calledAt).toBe(NOW.toISOString());
  });

  it('the call uses the configured grace minutes', async () => {
    const { svc, repo } = setup(cfg({ graceMinutes: 15 }));
    repo.entries = [entry({ id: 'e' })];
    expect((await svc.call('e', auth)).graceUntil).toBe(new Date(NOW.getTime() + 15 * 60_000).toISOString());
  });

  it('no WhatsApp is queued when the entry has no consent or no phone', async () => {
    const { svc, repo, messaging } = setup();
    repo.entries = [entry({ id: 'a', whatsappConsent: false, phoneE164: null }), entry({ id: 'b', whatsappConsent: false })];
    await svc.call('a', auth);
    await svc.call('b', auth);
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });

  it.each([['WAITING'], ['CALLED']] as const)('hold is allowed from %s', async (from) => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: from, graceUntil: NOW })];
    const v = await svc.hold('e', auth);
    expect(v.status).toBe('ON_HOLD');
    expect(v.graceUntil).toBeNull();
  });

  it.each(['ON_HOLD', 'SEATED', 'CANCELLED', 'NO_SHOW'] as const)('hold is refused from %s', async (from) => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: from })];
    expect(await codeOf(svc.hold('e', auth))).toMatchObject({ code: 'QUEUE_BAD_STATUS' });
  });

  it('resume only works from ON_HOLD', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'h', status: 'ON_HOLD' }), entry({ id: 'w' }), entry({ id: 'c', status: 'CALLED' })];
    expect((await svc.resume('h', auth)).status).toBe('WAITING');
    expect(await codeOf(svc.resume('w', auth))).toMatchObject({ code: 'QUEUE_BAD_STATUS' });
    expect(await codeOf(svc.resume('c', auth))).toMatchObject({ code: 'QUEUE_BAD_STATUS' });
  });

  it.each(['WAITING', 'ON_HOLD', 'CALLED'] as const)('no-show from %s closes the entry and queues NO_SHOW', async (from) => {
    const { svc, repo, kinds } = setup();
    repo.entries = [entry({ id: 'e', status: from })];
    const v = await svc.noShow('e', auth);
    expect(v).toMatchObject({ status: 'NO_SHOW', position: null, closedAt: NOW.toISOString() });
    expect(kinds()).toEqual(['NO_SHOW']);
  });

  it.each(['SEATED', 'CANCELLED', 'NO_SHOW'] as const)('no-show and cancel are refused from %s', async (from) => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: from })];
    expect(await codeOf(svc.noShow('e', auth))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
    expect(await codeOf(svc.cancel('e', {}, auth))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
  });

  it('cancel records the reason and queues CANCELLED', async () => {
    const { svc, repo, kinds } = setup();
    repo.entries = [entry({ id: 'e' })];
    const v = await svc.cancel('e', { reason: 'left' }, auth);
    expect(v.status).toBe('CANCELLED');
    expect(repo.entries[0].closedReason).toBe('left');
    expect(kinds()).toEqual(['CANCELLED']);
  });

  it('an unknown entry is 404 and another outlet cannot be reached', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', outletId: 'other' })];
    expect(await codeOf(svc.call('e', auth))).toMatchObject({ status: 404, code: 'QUEUE_ENTRY_NOT_FOUND' });
    expect(await codeOf(svc.call('zzz', auth))).toMatchObject({ status: 404 });
  });

  it('loses a race cleanly: the compare-and-set refuses a second change', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' })];
    repo.transition = async () => 0; // somebody else got there first
    expect(await codeOf(svc.call('e', auth))).toMatchObject({ code: 'QUEUE_BAD_STATUS' });
  });

  it('publishes queue.updated after each change', async () => {
    const { svc, repo, events } = setup();
    repo.entries = [entry({ id: 'e' })];
    await svc.hold('e', auth);
    expect(events()).toEqual([expect.objectContaining({ event: 'queue.updated', payload: { entryId: 'e', status: 'ON_HOLD' } })]);
  });
});

describe('QueueService.update (PATCH)', () => {
  it('edits name, party, area and notes and returns the view', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' })];
    const v = await svc.update('e', { guestName: ' Priya M ', partySize: 4, areaId: 'a-in', notes: 'birthday' }, auth);
    expect(v).toMatchObject({ guestName: 'Priya M', partySize: 4, group: 'B', notes: 'birthday', area: { id: 'a-in', name: 'Indoor' } });
  });

  it('areaId null means Any', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', areaId: 'a-roof' })];
    expect((await svc.update('e', { areaId: null }, auth)).area).toBeNull();
  });

  it('changes the phone and its hash; an empty phone clears both and the consent', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' })];
    await svc.update('e', { phone: '9123456789' }, auth);
    expect(repo.entries[0].phoneE164).toBe('+919123456789');
    expect(repo.entries[0].phoneHash).toHaveLength(64);
    await svc.update('e', { phone: '' }, auth);
    expect(repo.entries[0]).toMatchObject({ phoneE164: null, phoneHash: null, whatsappConsent: false });
  });

  it('refuses a phone on an entry without consent, and a bad phone', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'n', whatsappConsent: false, phoneE164: null }), entry({ id: 'y' })];
    expect(await codeOf(svc.update('n', { phone: '9123456789' }, auth))).toMatchObject({ code: 'CONSENT_REQUIRED' });
    expect(await codeOf(svc.update('y', { phone: '123' }, auth))).toMatchObject({ code: 'PHONE_INVALID' });
  });

  it('refuses an empty name and an unknown area', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' })];
    expect(await codeOf(svc.update('e', { guestName: ' ' }, auth))).toMatchObject({ code: 'GUEST_NAME_REQUIRED' });
    expect(await codeOf(svc.update('e', { areaId: 'zz' }, auth))).toMatchObject({ code: 'AREA_NOT_FOUND' });
  });

  it.each(['SEATED', 'CANCELLED', 'NO_SHOW'] as const)('a %s entry is QUEUE_ENTRY_CLOSED (409)', async (s) => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: s })];
    expect(await codeOf(svc.update('e', { notes: 'x' }, auth))).toMatchObject({ status: 409, code: 'QUEUE_ENTRY_CLOSED' });
  });
});

describe('QueueService.seat', () => {
  it('without a tab: claims the table FREE/RESERVED to OCCUPIED and seats the party', async () => {
    const { svc, repo, ordersRepo, tabs, events } = setup();
    repo.entries = [entry({ id: 'e', status: 'CALLED' })];
    const v = await svc.seat('e', { tableId: 'r5' }, auth);
    expect(ordersRepo.claimTable).toHaveBeenCalledWith(expect.anything(), 'r5', 'o1', ['FREE', 'RESERVED'], 'OCCUPIED');
    expect(tabs.moveToTable).not.toHaveBeenCalled();
    expect(v).toMatchObject({ status: 'SEATED', table: { id: 'r5', name: 'R5' }, position: null });
    expect(repo.entries[0]).toMatchObject({ tableId: 'r5', seatedAt: NOW, closedAt: NOW });
    expect(events()).toEqual([expect.objectContaining({ event: 'queue.updated', payload: { entryId: 'e', status: 'SEATED' } })]);
  });

  it('TABLE_OCCUPIED (409) when the table cannot be claimed, and the entry stays as it was', async () => {
    const { svc, repo, state } = setup();
    repo.entries = [entry({ id: 'e', status: 'CALLED' })];
    state.claim = 0;
    expect(await codeOf(svc.seat('e', { tableId: 'i1' }, auth))).toMatchObject({ status: 409, code: 'TABLE_OCCUPIED' });
    expect(repo.entries[0].status).toBe('CALLED');
  });

  it('TABLE_NOT_FOUND (404) for an unknown table', async () => {
    const { svc, repo, state } = setup();
    repo.entries = [entry({ id: 'e' })];
    state.table = false;
    expect(await codeOf(svc.seat('e', { tableId: 'zz' }, auth))).toMatchObject({ status: 404, code: 'TABLE_NOT_FOUND' });
  });

  it('with a linked open tab: the tab moves to the table (which claims it) and the order gets the covers', async () => {
    const { svc, repo, ordersRepo, tabs } = setup();
    repo.tabs = [{ id: 'tab8', number: 'T-08', orderId: 'ord8', status: 'OPEN', tableId: null, linkType: 'BAR_SEAT' }];
    repo.entries = [entry({ id: 'e', status: 'CALLED', tabId: 'tab8', partySize: 6 })];
    const v = await svc.seat('e', { tableId: 'b2' }, auth);
    expect(tabs.moveToTable).toHaveBeenCalledWith('tab8', { tableId: 'b2' }, auth);
    expect(ordersRepo.claimTable).not.toHaveBeenCalled();
    expect(ordersRepo.updateOrder).toHaveBeenCalledWith(expect.anything(), 'ord8', { covers: 6 });
    expect(v).toMatchObject({ status: 'SEATED', table: { id: 'b2', name: 'B2' }, tab: { id: 'tab8', number: 'T-08' } });
  });

  it('a closed linked tab is ignored: the table is claimed directly', async () => {
    const { svc, repo, ordersRepo, tabs } = setup();
    repo.tabs = [{ id: 'tab8', number: 'T-08', orderId: 'ord8', status: 'CLOSED', tableId: null, linkType: 'BAR_SEAT' }];
    repo.entries = [entry({ id: 'e', tabId: 'tab8' })];
    await svc.seat('e', { tableId: 'b2' }, auth);
    expect(tabs.moveToTable).not.toHaveBeenCalled();
    expect(ordersRepo.claimTable).toHaveBeenCalled();
  });

  it('errors from the tab move pass through and the entry is not seated', async () => {
    const { svc, repo, tabs } = setup();
    repo.tabs = [{ id: 'tab8', number: 'T-08', orderId: 'ord8', status: 'OPEN', tableId: null, linkType: 'BAR_SEAT' }];
    repo.entries = [entry({ id: 'e', tabId: 'tab8' })];
    const { apiError } = await import('../../common/filters/api-error');
    tabs.moveToTable.mockRejectedValueOnce(apiError(409, 'TABLE_OCCUPIED', 'in use'));
    expect(await codeOf(svc.seat('e', { tableId: 'i1' }, auth))).toMatchObject({ code: 'TABLE_OCCUPIED' });
    expect(repo.entries[0].status).toBe('WAITING');
  });

  it.each(['SEATED', 'CANCELLED', 'NO_SHOW'] as const)('is refused from %s', async (s) => {
    const { svc, repo, ordersRepo } = setup();
    repo.entries = [entry({ id: 'e', status: s })];
    expect(await codeOf(svc.seat('e', { tableId: 'r5' }, auth))).toMatchObject({ status: 409, code: 'QUEUE_BAD_STATUS' });
    expect(ordersRepo.claimTable).not.toHaveBeenCalled();
  });

  it.each(['WAITING', 'ON_HOLD'] as const)('is allowed from %s', async (s) => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: s })];
    expect((await svc.seat('e', { tableId: 'r5' }, auth)).status).toBe('SEATED');
  });
});

describe('QueueService.linkTab', () => {
  const openTab = (over: any = {}) => ({ id: 'tab8', number: 'T-08', orderId: 'ord8', status: 'OPEN', tableId: null, linkType: 'BAR_SEAT', ...over });

  it('links an open counter tab and shows its number', async () => {
    const { svc, repo } = setup();
    repo.tabs = [openTab()];
    repo.entries = [entry({ id: 'e' })];
    expect((await svc.linkTab('e', { tabId: 'tab8' }, auth)).tab).toEqual({ id: 'tab8', number: 'T-08' });
  });

  it.each([
    ['closed', { status: 'CLOSED' }],
    ['void', { status: 'VOID' }],
    ['on a table', { tableId: 'b2', linkType: 'TABLE' }],
  ])('refuses a tab that is %s with TAB_NOT_LINKABLE (409)', async (_n, over) => {
    const { svc, repo } = setup();
    repo.tabs = [openTab(over)];
    repo.entries = [entry({ id: 'e' })];
    expect(await codeOf(svc.linkTab('e', { tabId: 'tab8' }, auth))).toMatchObject({ status: 409, code: 'TAB_NOT_LINKABLE' });
  });

  it('refuses a tab already linked to another waiting party, but not to the same one', async () => {
    const { svc, repo } = setup();
    repo.tabs = [openTab()];
    repo.entries = [entry({ id: 'e1', tabId: 'tab8' }), entry({ id: 'e2' })];
    expect(await codeOf(svc.linkTab('e2', { tabId: 'tab8' }, auth))).toMatchObject({ code: 'TAB_NOT_LINKABLE' });
    expect((await svc.linkTab('e1', { tabId: 'tab8' }, auth)).tab?.number).toBe('T-08');
  });

  it('404 for a tab of another outlet and 409 for a closed entry', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' }), entry({ id: 'done', status: 'SEATED' })];
    expect(await codeOf(svc.linkTab('e', { tabId: 'zz' }, auth))).toMatchObject({ status: 404, code: 'TAB_NOT_FOUND' });
    repo.tabs = [openTab()];
    expect(await codeOf(svc.linkTab('done', { tabId: 'tab8' }, auth))).toMatchObject({ status: 409, code: 'QUEUE_ENTRY_CLOSED' });
  });
});

describe('QueueService.suggestions and onTableFreed', () => {
  const t = (m: number) => new Date(NOW.getTime() - m * 60_000);

  it('suggests the best match for each free table, one per table', async () => {
    const { svc, repo } = setup();
    repo.entries = [
      entry({ id: 'p', partySize: 2, areaId: 'a-roof', createdAt: t(22), guestName: 'Priya' }),
      entry({ id: 'r', partySize: 4, areaId: 'a-in', createdAt: t(15), guestName: 'Rahul' }),
      entry({ id: 's', partySize: 6, areaId: null, createdAt: t(10), guestName: 'Sana' }),
    ];
    const { data } = await svc.suggestions(auth);
    expect(data.map((d) => [d.table.name, d.entry.id])).toEqual([['B2', 'r'], ['R5', 'p']]); // B2: the indoor party beats Any; R5: the rooftop pair
    expect(data[1].table).toEqual({ id: 'r5', name: 'R5', seats: 2, area: { id: 'a-roof', name: 'Rooftop' } });
    expect(data[1].entry.waitedMinutes).toBe(22);
  });

  it('prefers an exact area match over Any, then the longest wait', async () => {
    const { svc, repo } = setup();
    repo.tables = [{ id: 'r5', name: 'R5', seats: 2, areaId: 'a-roof', status: 'FREE' }];
    repo.entries = [
      entry({ id: 'any', partySize: 2, areaId: null, createdAt: t(40) }),
      entry({ id: 'roof', partySize: 2, areaId: 'a-roof', createdAt: t(10) }),
    ];
    expect((await svc.suggestions(auth)).data[0].entry.id).toBe('roof');
  });

  it('ignores called, on-hold, too-small and wrong-area parties and occupied tables', async () => {
    const { svc, repo } = setup();
    repo.entries = [
      entry({ partySize: 2, areaId: 'a-roof', status: 'CALLED' }),
      entry({ partySize: 2, areaId: 'a-roof', status: 'ON_HOLD' }),
      entry({ partySize: 2, areaId: 'a-in' }), // R5 is rooftop; B2 has 6 seats (needs 3+)
    ];
    expect((await svc.suggestions(auth)).data).toEqual([]);
  });

  it('respects minFillRatio', async () => {
    const { svc, repo } = setup(cfg({ minFillRatio: 0.2 }));
    repo.entries = [entry({ id: 'two', partySize: 2, areaId: 'a-in' })];
    expect((await svc.suggestions(auth)).data.map((d) => [d.table.name, d.entry.id])).toEqual([['B2', 'two']]);
  });

  it('onTableFreed publishes queue.suggestion when there is a match', async () => {
    const { svc, repo, events } = setup();
    repo.entries = [entry({ id: 'p', partySize: 2, areaId: 'a-roof' })];
    await svc.onTableFreed('r5');
    expect(events()).toEqual([expect.objectContaining({ event: 'queue.suggestion', outletId: 'o1', payload: { tableId: 'r5', entryId: 'p' } })]);
  });

  it('onTableFreed publishes nothing without a match, for a table that is not FREE, or when the queue is off', async () => {
    const a = setup();
    await a.svc.onTableFreed('r5');
    expect(a.realtime.publish).not.toHaveBeenCalled();

    const b = setup();
    b.repo.entries = [entry({ partySize: 4, areaId: 'a-in' })];
    await b.svc.onTableFreed('i1'); // occupied
    expect(b.realtime.publish).not.toHaveBeenCalled();

    const c = setup(cfg({ enabled: false }));
    c.repo.entries = [entry({ partySize: 2, areaId: 'a-roof' })];
    await c.svc.onTableFreed('r5');
    expect(c.realtime.publish).not.toHaveBeenCalled();
    await a.svc.onTableFreed('missing');
  });

  it('the hook is bound on module init and swallows handler errors', async () => {
    const { svc, repo, hooks, events } = setup();
    repo.entries = [entry({ id: 'p', partySize: 2, areaId: 'a-roof' })];
    svc.onModuleInit();
    hooks.tableFreed('r5');
    await new Promise((r) => setImmediate(r));
    await new Promise((r) => setImmediate(r));
    expect(events().map((e: any) => e.event)).toEqual(['queue.suggestion']);
    repo.findTableWithArea = async () => {
      throw new Error('boom');
    };
    expect(() => hooks.tableFreed('r5')).not.toThrow();
    await new Promise((r) => setImmediate(r));
  });
});

describe('QueueService.stats', () => {
  it('matches the rows', async () => {
    const { svc, repo } = setup();
    const t = (m: number) => new Date(NOW.getTime() - m * 60_000);
    repo.entries = [
      entry({ createdAt: t(50), status: 'WAITING' }),
      entry({ createdAt: t(20), status: 'ON_HOLD' }),
      entry({ createdAt: t(35), status: 'CALLED' }),
      entry({ createdAt: t(90), status: 'SEATED', seatedAt: t(70), closedAt: t(70) }), // waited 20
      entry({ createdAt: t(80), status: 'SEATED', seatedAt: t(40), closedAt: t(40) }), // waited 40
      entry({ createdAt: t(60), status: 'NO_SHOW', closedAt: t(30) }),
      entry({ createdAt: t(60), status: 'CANCELLED', closedAt: t(30) }),
    ];
    expect(await svc.stats(auth)).toEqual({ waiting: 2, avgWaitMinutes: 30, longestWaitMinutes: 50, seatedToday: 2, noShows: 1 });
  });

  it('is all zeros on an empty day', async () => {
    const { svc } = setup();
    expect(await svc.stats(auth)).toEqual({ waiting: 0, avgWaitMinutes: 0, longestWaitMinutes: 0, seatedToday: 0, noShows: 0 });
  });
});

describe('QueueService: calls from the inbound handler (Q-C)', () => {
  it('extendGrace adds 5 minutes once, only while CALLED', async () => {
    const { svc, repo, events } = setup();
    const until = new Date(NOW.getTime() + 4 * 60_000);
    repo.entries = [entry({ id: 'e', status: 'CALLED', graceUntil: until })];
    const first = await svc.extendGrace('e');
    expect(first.extended).toBe(true);
    expect(first.entry!.graceUntil!.getTime()).toBe(until.getTime() + 5 * 60_000);
    expect(first.entry!.graceExtended).toBe(true);
    expect(events().map((x: any) => x.event)).toEqual(['queue.updated']);

    const second = await svc.extendGrace('e');
    expect(second.extended).toBe(false);
    expect(second.entry!.graceUntil!.getTime()).toBe(until.getTime() + 5 * 60_000); // unchanged
  });

  it('extendGrace refuses a party that is not CALLED and an unknown entry', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'w' }), entry({ id: 'h', status: 'ON_HOLD' }), entry({ id: 's', status: 'SEATED' })];
    for (const id of ['w', 'h', 's']) expect((await svc.extendGrace(id)).extended).toBe(false);
    expect(await svc.extendGrace('zz')).toEqual({ extended: false, entry: null });
  });

  it('cancelBySystem cancels an active entry and queues no message itself', async () => {
    const { svc, repo, messaging } = setup();
    repo.entries = [entry({ id: 'e' })];
    const r = await svc.cancelBySystem('e');
    expect(r.cancelled).toBe(true);
    expect(r.entry!.status).toBe('CANCELLED');
    expect(repo.entries[0].closedReason).toBe('cancelled_by_guest');
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });

  it('cancelBySystem cancels nothing for a closed or unknown entry', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e', status: 'NO_SHOW' })];
    expect(await svc.cancelBySystem('e')).toMatchObject({ cancelled: false });
    expect(repo.entries[0].status).toBe('NO_SHOW');
    expect(await svc.cancelBySystem('zz')).toEqual({ cancelled: false, entry: null });
  });

  it('statusOf returns token, position, ETA and status', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'a', token: 'W-001', partySize: 2 }), entry({ id: 'b', token: 'W-002', partySize: 1 })];
    expect(await svc.statusOf('b')).toEqual({ token: 'W-002', position: 2, etaMinutes: 20, status: 'WAITING' });
    repo.entries.push(entry({ id: 'c', token: 'W-003', status: 'SEATED' }));
    expect(await svc.statusOf('c')).toEqual({ token: 'W-003', position: null, etaMinutes: null, status: 'SEATED' });
    expect(await svc.statusOf('zz')).toBeNull();
  });

  it('recordReply stores the keyword and tells the host screens', async () => {
    const { svc, repo, events } = setup();
    repo.entries = [entry({ id: 'e', status: 'CALLED' })];
    await svc.recordReply('e', '5 MIN');
    expect(repo.entries[0].lastReply).toBe('5 MIN');
    expect(events().map((x: any) => x.event)).toEqual(['queue.updated']);
  });

  it('markNoShowBySystem only acts on a CALLED entry', async () => {
    const { svc, repo, kinds } = setup();
    repo.entries = [entry({ id: 'c', status: 'CALLED' }), entry({ id: 'w' })];
    expect((await svc.markNoShowBySystem('c'))!.status).toBe('NO_SHOW');
    expect(kinds()).toEqual(['NO_SHOW']);
    expect(await svc.markNoShowBySystem('w')).toBeNull();
    expect(repo.entries[1].status).toBe('WAITING');
  });
});

describe('QueueService: messages and print', () => {
  it('lists the messages of an entry of this outlet only', async () => {
    const { svc, repo } = setup();
    repo.entries = [entry({ id: 'e' }), entry({ id: 'x', outletId: 'other' })];
    repo.messages = [{ id: 'm1', direction: 'OUT', channel: 'WHATSAPP', kind: 'TOKEN_CREATED', body: 'hi', status: 'SENT', createdAt: NOW }];
    expect((await svc.messages('e', auth)).data).toHaveLength(1);
    expect(await codeOf(svc.messages('x', auth))).toMatchObject({ status: 404 });
  });

  it('prints the paper token with position and ETA and returns the job id', async () => {
    const { svc, repo, print } = setup();
    repo.entries = [entry({ id: 'e', token: 'W-001', areaId: 'a-roof', guestName: 'Priya Menon', partySize: 2, whatsappConsent: false, phoneE164: null })];
    expect(await svc.printToken('e', auth)).toEqual({ printJobId: 'job1' });
    expect(print.queueQueueToken).toHaveBeenCalledWith('o1', {
      token: 'W-001', guestName: 'Priya Menon', partySize: 2, areaName: 'Rooftop', position: 1, etaMinutes: 10,
    });
  });

  it('a printer problem (409 from PrintService) reaches the caller', async () => {
    const { svc, repo, print } = setup();
    repo.entries = [entry({ id: 'e' })];
    const { apiError } = await import('../../common/filters/api-error');
    print.queueQueueToken.mockRejectedValueOnce(apiError(409, 'NO_RECEIPT_PRINTER', 'none'));
    expect(await codeOf(svc.printToken('e', auth))).toMatchObject({ code: 'NO_RECEIPT_PRINTER' });
  });
});

describe('QueueService walk-in protection (Phase 6 R-C)', () => {
  function withHooks(protectedIds: string[]) {
    const s = setup();
    const reservationHooks: any = { protectedTableIds: jest.fn(async () => new Set(protectedIds)) };
    const svc = new QueueService(s.repo as any, { get: async () => cfg() } as any, s.messaging, s.tabs, s.ordersRepo, s.print, s.realtime, s.hooks, undefined, reservationHooks);
    s.repo.entries = [
      entry({ id: 'p', partySize: 2, areaId: 'a-roof', guestName: 'Priya' }),
      entry({ id: 'r', partySize: 4, areaId: 'a-in', guestName: 'Rahul' }),
    ];
    return { ...s, svc, reservationHooks };
  }

  it('suggestions skip a table booked within the protection window', async () => {
    const s = withHooks(['b2']);
    const { data } = await s.svc.suggestions(auth);
    expect(data.map((d) => d.table.name)).toEqual(['R5']);
    expect(s.reservationHooks.protectedTableIds).toHaveBeenCalledWith('o1', NOW);
  });

  it('onTableFreed publishes no suggestion for a protected table', async () => {
    const s = withHooks(['r5']);
    await s.svc.onTableFreed('r5');
    expect(s.realtime.publish).not.toHaveBeenCalled();
    const open = withHooks([]);
    await open.svc.onTableFreed('r5');
    expect(open.realtime.publish).toHaveBeenCalledTimes(1);
  });

  it('behaves as before when no ReservationHooks is injected', async () => {
    const s = setup();
    s.repo.entries = [entry({ id: 'p', partySize: 2, areaId: 'a-roof' })];
    expect((await s.svc.suggestions(auth)).data.map((d) => d.table.name)).toEqual(['R5']);
    await s.svc.onTableFreed('r5');
    expect(s.realtime.publish).toHaveBeenCalledTimes(1);
  });
});
