import { redactObject } from '../../common/logging/redact';
import { metrics } from '../../common/logging/metrics';
import { fakeDiagRepo } from './diagnostics-test-kit';
import { DiagnosticsService } from './diagnostics.service';

const now = new Date('2026-12-08T10:00:00Z');
const base = { tenantId: 't1', source: 'API' as const, severity: 'ERROR' as const, message: 'boom' };

function setup(level: string | null, extra: any = {}) {
  const kit = fakeDiagRepo({ consent: level ? { t1: { tenantId: 't1', level, fullUntil: extra.fullUntil ?? null } } : {}, session: extra.session });
  const svc = new DiagnosticsService(kit.repo);
  let clock = now;
  svc.now = () => clock;
  return { ...kit, svc, tick: (ms: number) => (clock = new Date(clock.getTime() + ms)) };
}

describe('DiagnosticsService.record', () => {
  it('masks phone, e-mail, card and token samples in message and context before storing', async () => {
    const s = setup('STANDARD');
    const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcDEF123_-';
    await s.svc.record({
      ...base,
      message: `Call 9876543210 or a@b.com card 4111 1111 1111 1111 token ${jwt} pin=1234 total ₹1,250`,
      context: { customerPhone: '+91 98765 43210', email: 'x@y.com', note: 'ring 9123456780', authToken: jwt },
    });
    const stored = JSON.stringify(s.events[0]);
    for (const secret of ['9876543210', 'a@b.com', '4111 1111 1111 1111', jwt, 'pin=1234', '1,250', 'x@y.com', '9123456780', '98765 43210']) {
      expect(stored).not.toContain(secret);
    }
    expect(s.events[0].message).toContain('••••3210');
    expect(s.events[0].context).toEqual(redactObject(s.events[0].context));
  });

  it('OFF stores nothing; ERRORS_ONLY stores errors but not warnings; STANDARD stores warnings; DEBUG only in FULL', async () => {
    const off = setup('OFF');
    await off.svc.record(base);
    expect(off.events).toHaveLength(0);

    const errs = setup('ERRORS_ONLY');
    await errs.svc.record(base);
    await errs.svc.record({ ...base, severity: 'WARN', message: 'slow' });
    expect(errs.events.map((e) => e.severity)).toEqual(['ERROR']);

    const std = setup('STANDARD');
    await std.svc.record({ ...base, severity: 'WARN', message: 'slow' });
    await std.svc.record({ ...base, severity: 'DEBUG', message: 'trace' });
    expect(std.events.map((e) => e.severity)).toEqual(['WARN']);

    const full = setup('FULL_DIAGNOSTIC', { fullUntil: new Date(now.getTime() + 3600_000) });
    await full.svc.record({ ...base, severity: 'DEBUG', message: 'trace' });
    expect(full.events).toHaveLength(1);
  });

  it('an expired FULL window counts as STANDARD', async () => {
    const s = setup('FULL_DIAGNOSTIC', { fullUntil: new Date(now.getTime() - 1000) });
    await s.svc.record({ ...base, severity: 'DEBUG', message: 'trace' });
    expect(s.events).toHaveLength(0);
  });

  it('an ACTIVE support session counts as FULL until endsAt, even when the level is OFF', async () => {
    const session = { tenantId: 't1', status: 'ACTIVE', endsAt: new Date(now.getTime() + 600_000), scope: ['LOGS'] };
    const s = setup('OFF', { session });
    await s.svc.record({ ...base, severity: 'DEBUG', message: 'trace' });
    expect(s.events).toHaveLength(1);
    s.tick(11 * 60_000); // past endsAt
    await s.svc.record({ ...base, severity: 'ERROR', message: 'after' });
    expect(s.events).toHaveLength(1);
  });

  it('upserts by fingerprint within an hour (count++), then starts a new row', async () => {
    const s = setup('STANDARD');
    await s.svc.record({ ...base, code: 'E1', message: 'Order 123 failed' });
    s.tick(10 * 60_000);
    await s.svc.record({ ...base, code: 'E1', message: 'Order 456 failed' }); // digits are stripped by the fingerprint
    expect(s.events).toHaveLength(1);
    expect(s.events[0].count).toBe(2);
    s.tick(61 * 60_000);
    await s.svc.record({ ...base, code: 'E1', message: 'Order 789 failed' });
    expect(s.events).toHaveLength(2);
  });

  it('never throws, even when the repository does, and counts stored events in metrics', async () => {
    const s = setup('STANDARD');
    s.repo.createEvent.mockRejectedValueOnce(new Error('db down'));
    await expect(s.svc.record(base)).resolves.toBeUndefined();
    metrics.reset();
    await s.svc.record({ ...base, message: 'other' });
    expect(metrics.value('diag_events_total', { severity: 'ERROR' })).toBe(1);
    await expect(new DiagnosticsService(undefined).record(base)).resolves.toBeUndefined();
  });
});
