import { fakeDiagRepo } from './diagnostics-test-kit';
import { ConsentService } from './consent.service';

const now = new Date('2026-12-08T10:00:00Z');
const auth: any = { tenantId: 't1', userId: 'u1' };

function setup(consent?: any) {
  const kit = fakeDiagRepo({ consent: consent ? { t1: consent } : {} });
  kit.repo.expiredFullTenants = jest.fn(async () =>
    Object.values(kit.consents).filter((c: any) => c.level === 'FULL_DIAGNOSTIC' && c.fullUntil <= now).map((c: any) => ({ tenantId: c.tenantId })));
  kit.repo.resetExpiredFull = jest.fn(async () => {
    for (const c of Object.values(kit.consents) as any[]) if (c.level === 'FULL_DIAGNOSTIC' && c.fullUntil <= now) Object.assign(c, { level: 'STANDARD', fullUntil: null });
    return { count: 1 };
  });
  const svc = new ConsentService(kit.repo);
  svc.now = () => now;
  return { ...kit, svc };
}

describe('ConsentService', () => {
  it('defaults to Errors only and always allows live sessions', async () => {
    expect(await setup().svc.get('t1')).toEqual({ level: 'ERRORS_ONLY', fullUntil: null, liveSessionsAllowed: true });
  });

  it('FULL sets fullUntil to now + 24 h and the change is audited', async () => {
    const s = setup({ tenantId: 't1', level: 'STANDARD', fullUntil: null });
    const r = await s.svc.set(auth, 'FULL_DIAGNOSTIC');
    expect(r.fullUntil).toEqual(new Date('2026-12-09T10:00:00Z'));
    expect(s.audits[0].slice(0, 4)).toEqual(['t1', 'u1', 'CONSENT_CHANGED', 'diagnostics_consent']);
    expect(s.audits[0][4]).toMatchObject({ from: 'STANDARD', to: 'FULL_DIAGNOSTIC' });
    const back = await s.svc.set(auth, 'STANDARD');
    expect(back.fullUntil).toBeNull();
  });

  it('shows an expired FULL window as Standard and the job resets it', async () => {
    const s = setup({ tenantId: 't1', level: 'FULL_DIAGNOSTIC', fullUntil: new Date(now.getTime() - 1000) });
    expect((await s.svc.get('t1')).level).toBe('STANDARD');
    expect(await s.svc.resetExpired(now)).toBe(1);
    expect(s.consents.t1).toMatchObject({ level: 'STANDARD', fullUntil: null });
    expect(await s.svc.resetExpired(now)).toBe(0);
  });

  it('end-all-access ends sessions and sets Errors only', async () => {
    const s = setup({ tenantId: 't1', level: 'STANDARD', fullUntil: null });
    s.setSession({ tenantId: 't1', status: 'ACTIVE', endsAt: new Date(now.getTime() + 60_000) });
    const r = await s.svc.endAllAccess(auth);
    expect(r).toEqual({ ended: 1, level: 'ERRORS_ONLY' });
    expect(s.consents.t1.level).toBe('ERRORS_ONLY');
    expect(s.audits[s.audits.length - 1][2]).toBe('END_ALL_ACCESS');
  });

  it('verbose logs is a one hour FULL window', async () => {
    const s = setup({ tenantId: 't1', level: 'OFF', fullUntil: null });
    const until = await s.svc.verboseWindow('t1', 'pu1');
    expect(until).toEqual(new Date('2026-12-08T11:00:00Z'));
    expect(s.consents.t1.level).toBe('FULL_DIAGNOSTIC');
  });
});
