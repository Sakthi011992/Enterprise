import { ActionsService } from './actions.service';
import { fakeSupportRepo } from './support-test-kit';

const t0 = new Date('2026-12-08T10:00:00Z');

function setup(opts: { status?: string; scope?: string[]; endsInMin?: number } = {}) {
  const kit = fakeSupportRepo();
  kit.sessions.push({
    id: 's1', tenantId: 't1', deviceId: 'd1', status: opts.status ?? 'ACTIVE', scope: opts.scope ?? ['LOGS', 'ACTIONS', 'VIEW_AS'],
    endsAt: new Date(t0.getTime() + (opts.endsInMin ?? 30) * 60_000), minutes: 30,
  });
  kit.printJobs.push({ tenantId: 't1', outletId: 'o1', status: 'QUEUED' }, { tenantId: 't1', outletId: 'o1', status: 'SENT' }, { tenantId: 't1', outletId: 'o1', status: 'DONE' }, { tenantId: 't1', outletId: 'o2', status: 'QUEUED' });
  const consent = { verboseWindow: jest.fn(async () => new Date('2026-12-08T11:00:00Z')) };
  const jwt = { signAsync: jest.fn(async () => 'signed.jwt.token') };
  const config = { get: jest.fn(() => 'secret') };
  const realtime = { emitToOutlet: jest.fn() };
  const entitlements = { invalidate: jest.fn() };
  const audit = { log: jest.fn(async () => undefined) };
  const alerts = { raise: jest.fn(async () => undefined) };
  const svc = new ActionsService(kit.repo, consent as never, jwt as never, config as never, realtime as never, entitlements as never, audit as never, alerts as never);
  svc.now = () => t0;
  return { ...kit, svc, consent, jwt, realtime, entitlements, audit, alerts };
}

describe('ActionsService.perform', () => {
  it('refuses unless the session is ACTIVE, not past endsAt, and has the ACTIONS scope', async () => {
    await expect(setup({ status: 'REQUESTED' }).svc.perform('pu1', 's1', { action: 'REFRESH_CONFIG' })).rejects.toMatchObject({ status: 409 });
    await expect(setup({ endsInMin: -1 }).svc.perform('pu1', 's1', { action: 'REFRESH_CONFIG' })).rejects.toMatchObject({ status: 409 });
    await expect(setup({ scope: ['LOGS'] }).svc.perform('pu1', 's1', { action: 'REFRESH_CONFIG' })).rejects.toMatchObject({ status: 403 });
    await expect(setup().svc.perform('pu1', 'nope', { action: 'REFRESH_CONFIG' })).rejects.toMatchObject({ status: 404 });
  });

  it('realtime actions emit support.command to the device outlet and are recorded', async () => {
    const s = setup();
    await s.svc.perform('pu1', 's1', { action: 'RESTART_APP' });
    expect(s.realtime.emitToOutlet).toHaveBeenCalledWith('o1', 'support.command', { sessionId: 's1', action: 'RESTART_APP', deviceId: 'd1', target: null });
    expect(s.actions[0]).toMatchObject({ sessionId: 's1', tenantId: 't1', action: 'RESTART_APP', platformUserId: 'pu1' });
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'SUPPORT_ACTION', tenantId: 't1' }));
  });

  it('without a device the command goes to every outlet of the tenant', async () => {
    const s = setup();
    s.sessions[0].deviceId = null;
    await s.svc.perform('pu1', 's1', { action: 'REFRESH_CONFIG' });
    expect(s.realtime.emitToOutlet).toHaveBeenCalledTimes(2);
  });

  it('CLEAR_PRINT_QUEUE fails queued and sent jobs of the outlet only, and tells the outlet', async () => {
    const s = setup();
    const a: any = await s.svc.perform('pu1', 's1', { action: 'CLEAR_PRINT_QUEUE' });
    expect(a.result).toBe('Cleared 2 print job(s)');
    expect(s.printJobs.map((j) => j.status)).toEqual(['FAILED', 'FAILED', 'DONE', 'QUEUED']);
    expect(s.realtime.emitToOutlet).toHaveBeenCalledWith('o1', 'support.command', expect.objectContaining({ action: 'CLEAR_PRINT_QUEUE' }));
  });

  it('ROLLBACK_FLAG turns the flag off for this tenant, invalidates entitlements and alerts', async () => {
    const s = setup();
    await s.svc.perform('pu1', 's1', { action: 'ROLLBACK_FLAG', target: 'printing.retry_v2' });
    expect(s.flags).toEqual([expect.objectContaining({ tenantId: 't1', flagKey: 'printing.retry_v2', enabled: false, setById: 'pu1' })]);
    expect(s.entitlements.invalidate).toHaveBeenCalledWith('t1');
    expect(s.alerts.raise).toHaveBeenCalledWith(expect.objectContaining({ kind: 'FLAG_ROLLBACK', tenantId: 't1' }));
    await expect(s.svc.perform('pu1', 's1', { action: 'ROLLBACK_FLAG' })).rejects.toMatchObject({ status: 400 });
  });

  it('VERBOSE_LOGS opens the one hour FULL window', async () => {
    const s = setup();
    const a: any = await s.svc.perform('pu1', 's1', { action: 'VERBOSE_LOGS' });
    expect(s.consent.verboseWindow).toHaveBeenCalledWith('t1', 'pu1');
    expect(a.result).toContain('2026-12-08T11:00:00.000Z');
  });
});

describe('ActionsService.viewAs', () => {
  const target = { outletId: 'o1', personaId: 'p1', persona: { key: 'admin' }, user: { id: 'u1', username: 'admin', tokenVersion: 3 } };

  it('signs a tenant token with imp and a 30 min lifetime, and records VIEW_AS', async () => {
    const s = setup();
    s.printersAdmin.target = target;
    const r: any = await s.svc.viewAs('pu1', 's1');
    const [claims, opts] = s.jwt.signAsync.mock.calls[0] as unknown as [any, any];
    expect(claims).toEqual({ sub: 'u1', username: 'admin', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'admin', tokenVersion: 3, imp: 'pu1', sid: 's1' });
    expect(opts).toEqual({ secret: 'secret', expiresIn: 1800 });
    expect(r).toMatchObject({ accessToken: 'signed.jwt.token', readOnly: true, tenantId: 't1', outletId: 'o1' });
    expect(s.actions[0]).toMatchObject({ action: 'VIEW_AS', platformUserId: 'pu1' });
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'SUPPORT_VIEW_AS' }));
  });

  it('is shorter when the session ends sooner, needs the VIEW_AS scope and an admin to view as', async () => {
    const s = setup({ endsInMin: 10 });
    s.printersAdmin.target = target;
    await s.svc.viewAs('pu1', 's1');
    expect((s.jwt.signAsync.mock.calls[0] as unknown as [any, any])[1].expiresIn).toBe(600);
    await expect(setup({ scope: ['LOGS', 'ACTIONS'] }).svc.viewAs('pu1', 's1')).rejects.toMatchObject({ status: 403 });
    await expect(setup().svc.viewAs('pu1', 's1')).rejects.toMatchObject({ status: 409 });
  });
});
