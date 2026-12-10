import { fakeDiagRepo } from './diagnostics-test-kit';
import { ClientEventsRateLimiter, ClientEventsService, sourceForClientCode } from './client-events.service';
import { DiagnosticsService } from './diagnostics.service';

const now = new Date('2026-12-08T10:00:00Z');
const auth: any = { tenantId: 't1', outletId: 'o1', userId: 'u1' };

function setup(level = 'STANDARD') {
  const kit = fakeDiagRepo({ consent: { t1: { tenantId: 't1', level, fullUntil: null } } });
  kit.devices.push({ id: 'd1', tenantId: 't1', outletId: 'o2', name: 'POS 1', type: 'POS_TABLET', lastSeenAt: null });
  const diag = new DiagnosticsService(kit.repo);
  diag.now = () => now;
  const limiter = new ClientEventsRateLimiter();
  const svc = new ClientEventsService(kit.repo, diag, limiter);
  svc.now = () => now;
  return { ...kit, svc, limiter };
}

describe('ClientEventsService', () => {
  it('a heartbeat (no events) updates lastSeenAt, appVersion and mode', async () => {
    const s = setup();
    await expect(s.svc.ingest(auth, { deviceId: 'd1', appVersion: '1.4.2', mode: 'POS' })).resolves.toEqual({ accepted: 0 });
    expect(s.devices[0]).toMatchObject({ lastSeenAt: now, appVersion: '1.4.2', mode: 'POS' });
    expect(s.devices[0].lastErrorAt).toBeUndefined();
  });

  it('records events under consent with the device outlet, flags and mapped source', async () => {
    const s = setup();
    await s.svc.ingest(auth, {
      deviceId: 'd1',
      appVersion: '1.4.2',
      mode: 'POS',
      events: [
        { severity: 'ERROR', code: 'UNCAUGHT', message: 'Null check failed for 9876543210', flagKeys: ['qr_ordering.v2'] },
        { severity: 'WARN', code: 'SLOW_FRAME', message: 'frame 812 ms', durationMs: 812 },
        { severity: 'ERROR', code: 'PAYMENT_DECLINED', message: 'declined' },
      ],
    });
    expect(s.events.map((e) => e.source)).toEqual(['CLIENT', 'DEVICE', 'PAYMENT']);
    expect(s.events[0]).toMatchObject({ outletId: 'o2', deviceId: 'd1', appVersion: '1.4.2', flagKeys: ['qr_ordering.v2'] });
    expect(s.events[0].message).not.toContain('9876543210');
    expect(s.devices[0].lastErrorAt).toEqual(now);
  });

  it('stores nothing at Off but still counts the heartbeat', async () => {
    const s = setup('OFF');
    await s.svc.ingest(auth, { deviceId: 'd1', appVersion: '1', events: [{ severity: 'ERROR', message: 'x' }] });
    expect(s.events).toHaveLength(0);
    expect(s.devices[0].lastSeenAt).toEqual(now);
  });

  it('refuses another tenant\'s device', async () => {
    const s = setup();
    await expect(s.svc.ingest(auth, { deviceId: 'nope' })).rejects.toMatchObject({ status: 404 });
  });

  it('is rate limited (429 RATE_LIMITED) per device', async () => {
    const s = setup();
    s.limiter.now = () => 1_000;
    for (let i = 0; i < 30; i++) await s.svc.ingest(auth, { deviceId: 'd1' });
    await expect(s.svc.ingest(auth, { deviceId: 'd1' })).rejects.toMatchObject({ status: 429, response: { code: 'RATE_LIMITED' } });
    s.limiter.now = () => 62_000;
    await expect(s.svc.ingest(auth, { deviceId: 'd1' })).resolves.toBeDefined();
  });

  it('maps codes to sources', () => {
    expect(sourceForClientCode('payment_failed')).toBe('PAYMENT');
    expect(sourceForClientCode('OFFLINE_QUEUE')).toBe('DEVICE');
    expect(sourceForClientCode(undefined)).toBe('CLIENT');
  });
});
