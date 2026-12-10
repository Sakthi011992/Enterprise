import { SessionsService } from './sessions.service';
import { fakeSupportRepo } from './support-test-kit';

const t0 = new Date('2026-12-08T10:00:00Z');
const admin: any = { tenantId: 't1', outletId: 'o1', userId: 'u1' };

function setup() {
  const kit = fakeSupportRepo();
  const audit = { log: jest.fn(async () => undefined) };
  const svc = new SessionsService(kit.repo, audit as never);
  let clock = t0;
  svc.now = () => clock;
  return { ...kit, svc, audit, at: (d: Date) => (clock = d) };
}

const request = { tenantId: 't1', deviceId: 'd1', reason: 'POS terminal 1 will not print', scope: ['LOGS', 'ACTIONS'] };

describe('SessionsService lifecycle', () => {
  it('support requests a session, the tenant is notified, the tenant approves for 30 min, it expires', async () => {
    const s = setup();
    const created = await s.svc.request('pu1', request);
    expect(created).toMatchObject({ status: 'REQUESTED', minutes: 30, scope: ['LOGS', 'ACTIONS'], deviceId: 'd1' });
    expect(s.notifications[0]).toMatchObject({ tenantId: 't1', type: 'support', permissionKey: 'support.manage', data: { sessionId: created.id } });
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'SUPPORT_SESSION_REQUEST' }));

    const approved: any = await s.svc.decide(admin, created.id, true);
    expect(approved).toMatchObject({ status: 'ACTIVE', approvedById: 'u1', minutes: 30 });
    expect(approved.endsAt).toEqual(new Date('2026-12-08T10:30:00Z'));

    s.at(new Date('2026-12-08T10:29:00Z'));
    expect(await s.svc.runExpiry()).toEqual({ expired: 0, lapsed: 0 });
    s.at(new Date('2026-12-08T10:31:00Z'));
    expect(await s.svc.runExpiry()).toEqual({ expired: 1, lapsed: 0 });
    expect(s.sessions[0]).toMatchObject({ status: 'EXPIRED', endedBy: 'SYSTEM' });
  });

  it('the tenant can pick 60 minutes, decline, or end an active session', async () => {
    const s = setup();
    const a = await s.svc.request('pu1', request);
    const ok: any = await s.svc.decide(admin, a.id, true, 60);
    expect(ok.endsAt).toEqual(new Date('2026-12-08T11:00:00Z'));
    await expect(s.svc.decide(admin, a.id, true)).rejects.toMatchObject({ status: 409 });
    const ended: any = await s.svc.end(admin, a.id);
    expect(ended).toMatchObject({ status: 'ENDED', endedBy: 'TENANT:u1' });

    const b = await s.svc.request('pu1', request);
    expect(await s.svc.decide(admin, b.id, false)).toMatchObject({ status: 'DECLINED' });
  });

  it('only one open session per tenant; unknown tenant or device and other tenants\' sessions are refused', async () => {
    const s = setup();
    await s.svc.request('pu1', request);
    await expect(s.svc.request('pu1', request)).rejects.toMatchObject({ status: 409 });
    await expect(s.svc.request('pu1', { ...request, tenantId: 'nope' })).rejects.toMatchObject({ status: 404 });
    s.sessions[0].status = 'ENDED';
    await expect(s.svc.request('pu1', { ...request, deviceId: 'zzz' })).rejects.toMatchObject({ status: 404 });
    await expect(s.svc.decide({ ...admin, tenantId: 'other' }, s.sessions[0].id, true)).rejects.toMatchObject({ status: 404 });
  });

  it('unanswered requests lapse after 24 hours', async () => {
    const s = setup();
    await s.svc.request('pu1', request);
    s.sessions[0].createdAt = new Date('2026-12-07T09:00:00Z');
    expect(await s.svc.runExpiry(t0)).toEqual({ expired: 0, lapsed: 1 });
  });

  it('access log merges consent changes, sessions, actions and platform views, newest first', async () => {
    const s = setup();
    s.consentAudit.push({ id: 'c1', tenantId: 't1', actorId: 'u1', action: 'CONSENT_CHANGED', createdAt: new Date('2026-12-08T09:00:00Z'), metadata: { from: 'ERRORS_ONLY', to: 'STANDARD' } });
    s.consentAudit.push({ id: 'c2', tenantId: 'other', actorId: 'u9', action: 'CONSENT_CHANGED', createdAt: new Date('2026-12-08T09:30:00Z'), metadata: {} });
    s.platformAudit.push({ id: 'v1', tenantId: 't1', platformUserId: 'pu1', action: 'SUPPORT_LOGS_VIEW', createdAt: new Date('2026-12-08T09:30:00Z') });
    const sess: any = await s.svc.request('pu1', request);
    sess.createdAt = new Date('2026-12-08T10:00:00Z');
    await s.svc.decide(admin, sess.id, true);
    s.sessions[0].approvedAt = new Date('2026-12-08T10:01:00Z');
    s.actions.push({ id: 'a1', tenantId: 't1', platformUserId: 'pu1', action: 'CLEAR_PRINT_QUEUE', target: null, result: 'Cleared 3 print job(s)', createdAt: new Date('2026-12-08T10:05:00Z') });
    s.actions.push({ id: 'a2', tenantId: 't1', platformUserId: 'pu1', action: 'ROLLBACK_FLAG', target: 'printing.retry_v2', result: 'Flag off', createdAt: new Date('2026-12-08T10:06:00Z') });

    const log = (await s.svc.accessLog(admin)).data;
    const times = log.map((e) => e.at.getTime());
    expect([...times].sort((a, b) => b - a)).toEqual(times);
    expect(log.map((e) => e.kind)).toEqual(['ACTION', 'ACTION', 'SESSION', 'SESSION', 'PLATFORM_VIEW', 'CONSENT']);
    expect(log[0]).toMatchObject({ actor: 'Asha (support)', text: 'ROLLBACK_FLAG (printing.retry_v2): Flag off' });
    expect(log[5].text).toBe('Diagnostics level changed from ERRORS_ONLY to STANDARD');
    expect(log.some((e) => e.refId === 'c2')).toBe(false);
  });
});
