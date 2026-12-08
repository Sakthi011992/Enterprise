import { fakeDiagRepo } from './diagnostics-test-kit';
import { HealthService } from './health.service';

const now = new Date('2026-12-08T10:00:00Z');
const minutesAgo = (m: number) => new Date(now.getTime() - m * 60_000);

function setup() {
  const kit = fakeDiagRepo();
  kit.devices.push(
    { id: 'd1', tenantId: 't1', name: 'POS 1', type: 'POS_TABLET', outletId: 'o1', lastSeenAt: minutesAgo(1), appVersion: '1.4.2', mode: 'POS' },
    { id: 'd2', tenantId: 't1', name: 'KDS 1', type: 'KDS', outletId: 'o1', lastSeenAt: minutesAgo(30), appVersion: '1.4.1', mode: 'KDS' },
  );
  const svc = new HealthService(kit.repo);
  svc.now = () => now;
  return { ...kit, svc };
}

describe('HealthService', () => {
  it('builds the seven tiles; a stale screen makes overall DOWN', async () => {
    const s = setup();
    const h = await s.svc.health('t1');
    expect(h.tiles.map((t) => t.key)).toEqual(['pos_sync', 'printers', 'payments', 'whatsapp', 'screens', 'offline_queue', 'online_channels']);
    expect(h.tiles.find((t) => t.key === 'pos_sync')!.status).toBe('OK');
    expect(h.tiles.find((t) => t.key === 'screens')).toMatchObject({ status: 'DOWN', text: '0 of 1 screens online' });
    expect(h.overall).toBe('DOWN');
    expect(h.appVersion).toBe('1.4.2');
  });

  it('failed payments turn the payments tile WARN, five or more DOWN', async () => {
    const s = setup();
    s.devices[1].lastSeenAt = minutesAgo(1);
    s.events.push({ tenantId: 't1', source: 'PAYMENT', severity: 'ERROR', count: 1, lastSeenAt: minutesAgo(10), message: 'x' });
    let h = await s.svc.health('t1');
    expect(h.tiles.find((t) => t.key === 'payments')!.status).toBe('WARN');
    expect(h.overall).toBe('WARN');
    s.events[0].count = 5;
    h = await s.svc.health('t1');
    expect(h.tiles.find((t) => t.key === 'payments')!.status).toBe('DOWN');
  });

  it('groups issues by fingerprint and offers actions', async () => {
    const s = setup();
    const mk = (id: string, fp: string, over: any = {}) => ({ id, tenantId: 't1', fingerprint: fp, source: 'PRINT', severity: 'ERROR', message: 'Printer failed', count: 1, status: 'OPEN', lastSeenAt: minutesAgo(5), deviceId: null, ...over });
    s.events.push(mk('e1', 'fpA', { lastSeenAt: minutesAgo(2), count: 3 }), mk('e2', 'fpA', { lastSeenAt: minutesAgo(90) }), mk('e3', 'fpB', { source: 'CLIENT', deviceId: 'd1', message: 'Crash' }), mk('e4', 'fpC', { severity: 'INFO' }));
    const r = await s.svc.issues('t1', {});
    expect(r.data).toHaveLength(2);
    expect(r.data[0]).toMatchObject({ id: 'e1', count: 4, issue: 'Printer failed', actions: ['RETRY'] });
    expect(r.data[1]).toMatchObject({ id: 'e3', device: 'POS 1', actions: ['RESTART_DEVICE'] });
  });

  it('checks: latest run per check with history', async () => {
    const s = setup();
    s.checkRuns.push({ tenantId: 't1', check: 'db', ok: true, durationMs: 3, detail: null, createdAt: minutesAgo(20) }, { tenantId: 't1', check: 'db', ok: false, durationMs: 9, detail: 'down', createdAt: minutesAgo(10) });
    const r = await s.svc.checks('t1');
    expect(r.data).toEqual([{ check: 'db', ok: false, detail: 'down', durationMs: 9, at: minutesAgo(10), history: [{ ok: false, at: minutesAgo(10) }, { ok: true, at: minutesAgo(20) }] }]);
  });

  it('ticket snapshot: masked events of the last hour, health and versions', async () => {
    const s = setup();
    s.events.push({ tenantId: 't1', source: 'API', severity: 'ERROR', count: 1, lastSeenAt: minutesAgo(5), message: 'Call 9876543210', code: 'E', deviceId: null, appVersion: '1.4.2' }, { tenantId: 't1', source: 'API', severity: 'ERROR', count: 1, lastSeenAt: minutesAgo(120), message: 'old' });
    const snap = await s.svc.snapshot('t1');
    expect(snap.events).toHaveLength(1);
    expect(snap.events[0].message).toBe('Call ••••3210');
    expect(snap.versions.map((v) => v.appVersion)).toEqual(['1.4.2', '1.4.1']);
    expect(snap.health.tiles.length).toBe(7);
  });
});
