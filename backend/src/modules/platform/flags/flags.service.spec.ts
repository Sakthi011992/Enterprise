import { codeOf, fakeAudit, fakeHooks } from '../platform-test-kit';
import { FlagsService } from './flags.service';

const NOW = new Date('2026-12-20T10:00:00.000Z');
const flag = (over: any) => ({ key: 'qr_ordering.v2', description: null, stage: 'BETA', previousStage: 'INTERNAL', killed: false, killedReason: null, errorThresholdPct: '2.00', normalErrorPct: '0.40', ...over });

class FakeRepo {
  flags: any[] = [flag({})];
  stats = new Map<string, { total: number; errors: number }>();
  list = async () => this.flags.map((f) => ({ ...f }));
  find = async (k: string) => this.flags.find((f) => f.key === k) ?? null;
  update = async (k: string, d: any) => Object.assign(this.flags.find((f) => f.key === k), d);
  eventStats = async (k: string) => this.stats.get(k) ?? { total: 0, errors: 0 };
}

function setup() {
  const repo = new FakeRepo();
  const hooks = fakeHooks();
  const svc = new FlagsService(repo as any, fakeAudit(), hooks);
  svc.clock = () => NOW;
  return { repo, hooks, svc };
}

describe('auto-rollback job', () => {
  it('error rate above the threshold with >= 50 events rolls BETA back to the previous stage and raises FLAG_ROLLBACK', async () => {
    const s = setup();
    s.repo.stats.set('qr_ordering.v2', { total: 100, errors: 5 });
    expect(await s.svc.runOnce(NOW)).toEqual(['qr_ordering.v2']);
    expect(s.repo.flags[0]).toMatchObject({ stage: 'INTERNAL', previousStage: 'BETA' });
    expect(s.hooks.raiseAlert).toHaveBeenCalledWith(expect.objectContaining({ kind: 'FLAG_ROLLBACK', severity: 'P2' }));
    expect(s.hooks.invalidate).toHaveBeenCalled();
    expect(await s.svc.runOnce(NOW)).toEqual([]); // INTERNAL is not watched
  });

  it('does nothing below 50 events, at or below the threshold, for killed flags and for stages other than BETA / 25 %', async () => {
    const s = setup();
    s.repo.flags = [flag({ key: 'a' }), flag({ key: 'b' }), flag({ key: 'c', killed: true }), flag({ key: 'd', stage: 'ALL' }), flag({ key: 'e', stage: 'PERCENT_25', previousStage: 'ALL' })];
    s.repo.stats.set('a', { total: 49, errors: 49 });
    s.repo.stats.set('b', { total: 100, errors: 2 }); // exactly 2 %
    s.repo.stats.set('c', { total: 100, errors: 50 });
    s.repo.stats.set('d', { total: 100, errors: 50 });
    s.repo.stats.set('e', { total: 100, errors: 50 });
    expect(await s.svc.runOnce(NOW)).toEqual(['e']);
    expect(s.repo.flags.find((f) => f.key === 'e')).toMatchObject({ stage: 'INTERNAL' }); // previous (ALL) is not lower
    expect(s.hooks.raiseAlert).toHaveBeenCalledTimes(1);
  });

  it('list reports the beta error rate against the normal one', async () => {
    const s = setup();
    s.repo.stats.set('qr_ordering.v2', { total: 200, errors: 3 });
    expect(await s.svc.list()).toEqual([expect.objectContaining({ key: 'qr_ordering.v2', errorThresholdPct: 2, beta: { errorPct: 1.5, normalPct: 0.4, events24h: 200 } })]);
  });
});

describe('stage and kill switch', () => {
  it('stage keeps the previous stage; the kill switch needs a reason and invalidates all entitlements', async () => {
    const s = setup();
    await s.svc.setStage('qr_ordering.v2', 'PERCENT_25', { id: 'u1' });
    expect(s.repo.flags[0]).toMatchObject({ stage: 'PERCENT_25', previousStage: 'BETA' });
    expect((await codeOf(s.svc.kill('qr_ordering.v2', '  ', { id: 'u1' }))).code).toBe('REASON_REQUIRED');
    await s.svc.kill('qr_ordering.v2', 'Crashes on iPad', { id: 'u1' });
    expect(s.repo.flags[0]).toMatchObject({ killed: true, killedReason: 'Crashes on iPad' });
    expect(s.hooks.invalidate).toHaveBeenLastCalledWith();
    await s.svc.unkill('qr_ordering.v2', { id: 'u1' });
    expect(s.repo.flags[0]).toMatchObject({ killed: false, killedReason: null });
    expect((await codeOf(s.svc.setStage('nope', 'ALL', { id: 'u1' }))).code).toBe('FLAG_NOT_FOUND');
  });
});
