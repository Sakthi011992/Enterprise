import { fakeDiagRepo } from './diagnostics-test-kit';
import { ChecksService } from './checks.service';
import { DiagnosticsService } from './diagnostics.service';
import { WorkerHeartbeats } from './worker-heartbeats';

const now = new Date('2026-12-08T10:00:00Z');
const minutesAgo = (m: number) => new Date(now.getTime() - m * 60_000);

function setup() {
  const kit = fakeDiagRepo({ consent: { t1: { tenantId: 't1', level: 'STANDARD', fullUntil: null } } });
  kit.devices.push({ id: 'd1', tenantId: 't1', outletId: 'o1', name: 'Kitchen display 1', type: 'KDS', lastSeenAt: minutesAgo(25), isActive: true });
  kit.devices.push({ id: 'd2', tenantId: 't1', outletId: 'o1', name: 'POS 1', type: 'POS_TABLET', lastSeenAt: minutesAgo(1), isActive: true });
  const diag = new DiagnosticsService(kit.repo);
  diag.now = () => now;
  const alerts = { raise: jest.fn(async () => undefined) };
  const svc = new ChecksService(kit.repo, diag, alerts as never);
  svc.now = () => now;
  return { ...kit, svc, alerts };
}

describe('ChecksService', () => {
  beforeEach(() => WorkerHeartbeats.reset());

  it('stores five passing checks and a failing stale device heartbeat', async () => {
    const s = setup();
    const failed = await s.svc.runOnce(now);
    expect(failed).toBe(1);
    const byCheck = new Map(s.checkRuns.map((r) => [r.check, r]));
    expect([...byCheck.keys()].sort()).toEqual(['db', 'device_heartbeat:d1', 'device_heartbeat:d2', 'outbox_backlog', 'print_agent', 'whatsapp', 'workers']);
    expect(s.checkRuns.filter((r) => r.ok)).toHaveLength(6);
    expect(byCheck.get('device_heartbeat:d1')).toMatchObject({ ok: false, outletId: 'o1' });
    expect(byCheck.get('device_heartbeat:d1').detail).toContain('25 min');
    expect(byCheck.get('device_heartbeat:d2').ok).toBe(true);
  });

  it('a failure creates a CHECK event and one alert, not a new alert while it keeps failing', async () => {
    const s = setup();
    await s.svc.runOnce(now);
    expect(s.events.find((e) => e.source === 'CHECK')).toMatchObject({ severity: 'ERROR', code: 'CHECK_DEVICE_HEARTBEAT' });
    expect(s.alerts.raise).toHaveBeenCalledTimes(1);
    expect(s.alerts.raise).toHaveBeenCalledWith(expect.objectContaining({ kind: 'CHECK_FAILED', severity: 'P2', tenantId: 't1' }));

    await s.svc.runOnce(new Date(now.getTime() + 10 * 60_000)); // 10 minutes later: still stale
    // Other checks (e.g. workers that have not beaten in this fake) may newly fail, but the heartbeat alert is not repeated.
    const heartbeatAlerts = (s.alerts.raise.mock.calls as unknown as [{ title: string }][]).filter(([a]) => a.title === 'Check failed: device_heartbeat');
    expect(heartbeatAlerts).toHaveLength(1);
  });

  it('fails workers that stopped beating (more than 2 intervals) and backlogs', async () => {
    const s = setup();
    WorkerHeartbeats.beat('queue-sender', new Date(now.getTime() - 11_000)); // interval 5 s
    WorkerHeartbeats.beat('kds', new Date(now.getTime() - 30_000)); // interval 60 s: fine
    s.counters.staleOutbox = 2;
    s.counters.channels = 1;
    s.counters.staleSync = 1;
    await s.svc.runOnce(now);
    const by = new Map(s.checkRuns.map((r) => [r.check, r]));
    expect(by.get('workers')).toMatchObject({ ok: false, detail: 'Stale: queue-sender' });
    expect(by.get('outbox_backlog').ok).toBe(false);
    expect(by.get('sync_backlog').ok).toBe(false);
  });

  it('fails the db check when the ping fails and print_agent when the agent is quiet', async () => {
    const s = setup();
    s.devices.push({ id: 'p1', tenantId: 't1', outletId: 'o1', name: 'Agent', type: 'PRINTER', lastSeenAt: minutesAgo(5), isActive: true });
    s.repo.ping.mockRejectedValueOnce(new Error('connection refused'));
    await s.svc.runOnce(now);
    const by = new Map(s.checkRuns.map((r) => [r.check, r]));
    expect(by.get('db')).toMatchObject({ ok: false, detail: 'connection refused' });
    expect(by.get('print_agent').ok).toBe(false);
    expect(by.has('device_heartbeat:p1')).toBe(false);
  });

  it('whatsapp fails after a recent failed send', async () => {
    const s = setup();
    s.setLastWhatsapp({ status: 'FAILED', updatedAt: minutesAgo(5), error: 'template rejected' });
    await s.svc.runOnce(now);
    expect(s.checkRuns.find((r) => r.check === 'whatsapp')).toMatchObject({ ok: false });
  });
});
