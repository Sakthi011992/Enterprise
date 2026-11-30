import { QueueMonitorService } from './queue-monitor.service';
import { QueueService } from './queue.service';
import { auth, cfg, codeOf, entry, FakeQueueRepo, NOW } from './queue-test-kit';

const min = (m: number) => new Date(NOW.getTime() - m * 60_000);

function setup(config = cfg({ selfJoin: true }), deviceType = 'TV') {
  const repo = new FakeQueueRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const queue = new QueueService(repo as any, configSvc, {} as any, {} as any, {} as any, {} as any, {} as any, {} as any);
  const devices: any = { authenticate: jest.fn(async (key: string) => {
    if (key !== 'good') throw Object.assign(new Error('x'), { getStatus: () => 401, getResponse: () => ({ code: 'DEVICE_INVALID' }) });
    return { id: 'd1', outletId: 'o1', type: deviceType };
  }) };
  const svc = new QueueMonitorService(repo as any, configSvc, queue, devices);
  return { svc, repo, devices };
}

describe('QueueMonitorService.view', () => {
  it('splits now calling, up next (first 2 waiting) and the rest, with short names and no phones', async () => {
    const { svc, repo } = setup();
    repo.entries = [
      entry({ token: 'W-008', guestName: 'Rahul Sharma', status: 'CALLED', partySize: 4, calledAt: min(1), createdAt: min(50) }),
      entry({ token: 'W-009', guestName: 'Sana Khan', partySize: 6, createdAt: min(40) }),
      entry({ token: 'W-010', guestName: 'Priya Menon', partySize: 2, createdAt: min(30) }),
      entry({ token: 'W-011', guestName: 'Vikram', partySize: 3, status: 'ON_HOLD', createdAt: min(20) }),
      entry({ token: 'W-012', guestName: 'Ananya Iyer', partySize: 2, createdAt: min(10) }),
      entry({ token: 'W-013', guestName: 'Gone Guest', status: 'SEATED', createdAt: min(60) }),
      entry({ token: 'W-014', guestName: 'Cancelled One', status: 'CANCELLED', createdAt: min(60) }),
    ];
    const v = await svc.view('good', undefined, NOW);
    expect(v.outletName).toBe('Pegs & Bottles');
    expect(v.now).toBe(NOW.toISOString());
    expect(v.nowCalling).toEqual([{ token: 'W-008', name: 'Rahul S.' }]);
    // position 1 in each group comes first: W-009 (C), W-010 (A); W-012 is position 2 in group A
    expect(v.upNext).toEqual([
      { token: 'W-009', name: 'Sana K.', partySize: 6 },
      { token: 'W-010', name: 'Priya M.', partySize: 2 },
    ]);
    expect(v.waiting).toEqual([
      { token: 'W-011', name: 'Vikram', partySize: 3, status: 'ON_HOLD', etaMinutes: null },
      { token: 'W-012', name: 'Ananya I.', partySize: 2, status: 'WAITING', etaMinutes: 20 },
    ]);
    expect(JSON.stringify(v)).not.toMatch(/9876543210|Sharma|Menon|Gone|Cancelled/);
  });

  it('caps the waiting list at 12', async () => {
    const { svc, repo } = setup();
    repo.entries = Array.from({ length: 20 }, (_, i) => entry({ token: `W-${100 + i}`, createdAt: min(100 - i) }));
    const v = await svc.view('good', undefined, NOW);
    expect(v.upNext).toHaveLength(2);
    expect(v.waiting).toHaveLength(12);
  });

  it('carries languages, promo lines and the self-join URL', async () => {
    const { svc } = setup(cfg({ selfJoin: true, monitor: { languages: ['en', 'ta'], promo: ['Happy hour'] } }));
    const v = await svc.view('good', undefined, NOW);
    expect(v.languages).toEqual(['en', 'ta']);
    expect(v.promo).toEqual(['Happy hour']);
    expect(v.selfJoinUrl).toMatch(/\/q\/PB01$/);
  });

  it('selfJoinUrl is null when self join is off', async () => {
    expect((await setup(cfg({ selfJoin: false })).svc.view('good', undefined, NOW)).selfJoinUrl).toBeNull();
  });

  it('is empty on a quiet day', async () => {
    const v = await setup().svc.view('good', undefined, NOW);
    expect(v).toMatchObject({ nowCalling: [], waiting: [], upNext: [] });
  });

  it('accepts a KIOSK device too', async () => {
    expect((await setup(cfg(), 'KIOSK').svc.view('good', undefined, NOW)).outletName).toBe('Pegs & Bottles');
  });

  it('refuses other device types with DEVICE_INVALID (401)', async () => {
    expect(await codeOf(setup(cfg(), 'POS_TABLET').svc.view('good', undefined, NOW))).toMatchObject({ status: 401, code: 'DEVICE_INVALID' });
  });

  it('an invalid key is DEVICE_INVALID', async () => {
    expect(await codeOf(setup().svc.view('bad', undefined, NOW))).toMatchObject({ status: 401, code: 'DEVICE_INVALID' });
  });

  it('a staff user (no key) sees their own outlet', async () => {
    const { svc, devices } = setup();
    expect((await svc.view(undefined, auth, NOW)).outletName).toBe('Pegs & Bottles');
    expect(devices.authenticate).not.toHaveBeenCalled();
  });

  it('neither key nor user is DEVICE_INVALID', async () => {
    expect(await codeOf(setup().svc.view(undefined, undefined, NOW))).toMatchObject({ status: 401, code: 'DEVICE_INVALID' });
  });
});
