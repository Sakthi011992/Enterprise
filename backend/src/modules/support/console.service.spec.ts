import { fakeDiagRepo } from '../diagnostics/diagnostics-test-kit';
import { DiagnosticsService } from '../diagnostics/diagnostics.service';
import { requestStats } from '../diagnostics/request-stats';
import { ConsoleService } from './console.service';
import { IncidentsService } from './incidents.service';
import { SessionsService } from './sessions.service';
import { fakeSupportRepo } from './support-test-kit';
import { TicketsService } from './tickets.service';

const now = new Date('2026-12-08T10:00:00Z');

function setup(level: string, session: any = null) {
  const sup = fakeSupportRepo();
  const diagKit = fakeDiagRepo({ consent: { t1: { tenantId: 't1', level, fullUntil: null } }, session });
  const diag = new DiagnosticsService(diagKit.repo);
  diag.now = () => now;
  const audit = { log: jest.fn(async () => undefined) };
  const svc = new ConsoleService(sup.repo, diagKit.repo, diag, audit as never);
  svc.now = () => now;
  return { ...sup, diagKit, diag, svc, audit };
}

describe('ConsoleService.logs', () => {
  it('refuses with 403 CONSENT_REQUIRED at Off and Errors only', async () => {
    for (const level of ['OFF', 'ERRORS_ONLY']) {
      const s = setup(level);
      await expect(s.svc.logs('pu1', 't1', {})).rejects.toMatchObject({ status: 403, response: { code: 'CONSENT_REQUIRED' } });
      expect(s.audit.log).not.toHaveBeenCalled();
    }
  });

  it('serves masked warnings and errors at Standard, honours after/severity/device and audits the view', async () => {
    const s = setup('STANDARD');
    const at = (m: number) => new Date(now.getTime() - m * 60_000);
    s.diagKit.events.push(
      { id: 'e1', tenantId: 't1', source: 'API', severity: 'ERROR', message: 'Failure for 9876543210', count: 2, lastSeenAt: at(5), deviceId: 'd1', flagKeys: [] },
      { id: 'e2', tenantId: 't1', source: 'CLIENT', severity: 'WARN', message: 'slow', count: 1, lastSeenAt: at(3), deviceId: 'd2', flagKeys: [] },
      { id: 'e3', tenantId: 't1', source: 'API', severity: 'INFO', message: 'info', count: 1, lastSeenAt: at(2), deviceId: 'd1', flagKeys: [] },
      { id: 'e4', tenantId: 'other', source: 'API', severity: 'ERROR', message: 'other tenant', count: 1, lastSeenAt: at(1), flagKeys: [] },
    );
    const all = (await s.svc.logs('pu1', 't1', {})).data;
    expect(all.map((e: any) => e.id)).toEqual(['e2', 'e1']);
    expect(JSON.stringify(all)).not.toContain('9876543210');
    expect((await s.svc.logs('pu1', 't1', { severity: 'ERROR' })).data.map((e: any) => e.id)).toEqual(['e1']);
    expect((await s.svc.logs('pu1', 't1', { deviceId: 'd2' })).data.map((e: any) => e.id)).toEqual(['e2']);
    expect((await s.svc.logs('pu1', 't1', { after: at(4).toISOString() })).data.map((e: any) => e.id)).toEqual(['e2']);
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'SUPPORT_LOGS_VIEW', tenantId: 't1', platformUserId: 'pu1' }));
    await expect(s.svc.logs('pu1', 't1', { after: 'garbage' })).rejects.toMatchObject({ status: 400 });
  });

  it('an ACTIVE session with LOGS opens the tail even when the level is Off', async () => {
    const session = { tenantId: 't1', status: 'ACTIVE', endsAt: new Date(now.getTime() + 60_000), scope: ['LOGS'] };
    expect((await setup('OFF', session).svc.logs('pu1', 't1', {})).data).toEqual([]);
    const noLogs = { ...session, scope: ['ACTIONS'] };
    await expect(setup('OFF', noLogs).svc.logs('pu1', 't1', {})).rejects.toMatchObject({ status: 403 });
  });
});

describe('ConsoleService panels', () => {
  it('overview shows a P1 incident as INCIDENT and tenant panel carries the key signals', async () => {
    const s = setup('STANDARD');
    s.tickets.push({ id: 'k1', tenantId: 't1', status: 'OPEN', priority: 'P1' });
    const o = await s.svc.overview();
    expect(o.data[0]).toMatchObject({ tenantId: 't1', health: 'INCIDENT', openTickets: 1, p1Open: 1, accessLevel: 'STANDARD', plan: { key: 'enterprise' } });

    requestStats.reset();
    for (let i = 0; i < 50; i++) requestStats.count('t1', now);
    s.diagKit.events.push({ id: 'e1', tenantId: 't1', source: 'API', severity: 'ERROR', message: 'x', count: 5, lastSeenAt: now });
    s.diagKit.events.push({ id: 'e2', tenantId: 't1', source: 'PAYMENT', severity: 'ERROR', message: 'y', count: 2, lastSeenAt: now });
    const p: any = await s.svc.tenantPanel('pu1', 't1');
    expect(p).toMatchObject({ errors1h: 5, failedPayments1h: 2, errorRate1h: 10, accessLevel: 'STANDARD', devices: { online: 1, total: 1 }, appVersions: [{ version: '1.4.2', devices: 1 }] });
    await expect(s.svc.tenantPanel('pu1', 'nope')).rejects.toMatchObject({ status: 404 });
  });
});

describe('IncidentsService', () => {
  function incidentSetup() {
    const s = setup('STANDARD');
    const alerts = { raise: jest.fn(async () => undefined) };
    const tickets = new TicketsService(s.repo, { snapshot: jest.fn() } as never, s.audit as never, alerts as never);
    const sessions = new SessionsService(s.repo, s.audit as never);
    const inc = new IncidentsService(s.repo, s.diagKit.repo, tickets, sessions);
    requestStats.reset();
    return { ...s, alerts, inc };
  }

  it('opens one P1 ticket and one alert when errors exceed 10 % of 20+ requests in 15 minutes', async () => {
    const s = incidentSetup();
    for (let i = 0; i < 40; i++) requestStats.count('t1', new Date(now.getTime() - 5 * 60_000));
    s.diagKit.events.push({ id: 'e1', tenantId: 't1', source: 'API', severity: 'ERROR', message: 'boom', count: 5, lastSeenAt: new Date(now.getTime() - 60_000) });
    expect(await s.inc.runOnce(now)).toEqual(['t1']);
    expect(s.tickets).toHaveLength(1);
    expect(s.tickets[0]).toMatchObject({ priority: 'P1', source: 'AUTO_INCIDENT', tenantId: 't1' });
    expect(s.alerts.raise).toHaveBeenCalledTimes(1);
    expect(await s.inc.runOnce(new Date(now.getTime() + 60_000))).toEqual([]);
    expect(s.tickets).toHaveLength(1);
  });

  it('opens one for five failed payments even with few requests, and none below the thresholds', async () => {
    const s = incidentSetup();
    s.diagKit.events.push({ id: 'p1', tenantId: 't1', source: 'PAYMENT', severity: 'ERROR', message: 'declined', count: 4, lastSeenAt: now });
    expect(await s.inc.runOnce(now)).toEqual([]);
    s.diagKit.events[0].count = 5;
    expect(await s.inc.runOnce(now)).toEqual(['t1']);
  });

  it('ignores errors older than 15 minutes and rates at exactly 10 %', async () => {
    const s = incidentSetup();
    for (let i = 0; i < 100; i++) requestStats.count('t1', now);
    s.diagKit.events.push({ id: 'e1', tenantId: 't1', source: 'API', severity: 'ERROR', message: 'old', count: 50, lastSeenAt: new Date(now.getTime() - 20 * 60_000) });
    s.diagKit.events.push({ id: 'e2', tenantId: 't1', source: 'API', severity: 'ERROR', message: 'new', count: 10, lastSeenAt: now });
    expect(await s.inc.runOnce(now)).toEqual([]);
  });
});
