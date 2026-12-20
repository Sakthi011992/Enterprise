/** View-as tokens die with their support session. Security hardening (Dec 2026). */
import { ViewAsCheck, ViewAsSessionRow } from './view-as-check';

const NOW = Date.parse('2026-12-20T10:00:00Z');
const active: ViewAsSessionRow = { tenantId: 't1', status: 'ACTIVE', scope: ['LOGS', 'VIEW_AS'], endsAt: new Date(NOW + 10 * 60_000) };

function setup(row: ViewAsSessionRow | null) {
  let now = NOW;
  const state = { row };
  const load = jest.fn(async () => state.row);
  const check = new ViewAsCheck(load, () => now);
  return { check, load, state, advance: (ms: number) => (now += ms) };
}

describe('ViewAsCheck', () => {
  it('allows an active VIEW_AS session for the same tenant', async () => {
    expect(await setup(active).check.allowed('s1', 't1')).toBe(true);
  });

  it('refuses a missing session id, another tenant, no VIEW_AS scope, an ended or past session', async () => {
    expect(await setup(active).check.allowed(undefined, 't1')).toBe(false);
    expect(await setup(active).check.allowed('s1', 't2')).toBe(false);
    expect(await setup({ ...active, scope: ['LOGS'] }).check.allowed('s1', 't1')).toBe(false);
    expect(await setup({ ...active, status: 'ENDED' }).check.allowed('s1', 't1')).toBe(false);
    expect(await setup({ ...active, endsAt: new Date(NOW - 1) }).check.allowed('s1', 't1')).toBe(false);
    expect(await setup(null).check.allowed('s1', 't1')).toBe(false);
  });

  it('caches for 30 seconds, then sees the session has ended', async () => {
    const s = setup(active);
    expect(await s.check.allowed('s1', 't1')).toBe(true);
    s.state.row = { ...active, status: 'ENDED' };
    s.advance(10_000);
    expect(await s.check.allowed('s1', 't1')).toBe(true);
    expect(s.load).toHaveBeenCalledTimes(1);
    s.advance(21_000);
    expect(await s.check.allowed('s1', 't1')).toBe(false);
  });
});

describe('staff JwtStrategy with a view-as token', () => {
  // Imported here so the unit tests above stay independent of Nest.
  /* eslint-disable @typescript-eslint/no-var-requires */
  const { ConfigService } = require('@nestjs/config');
  const { JwtStrategy } = require('./jwt.strategy');
  const claims = { sub: 'u1', username: 'admin', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'admin', tokenVersion: 0, imp: 'pu1' };

  function strategy(session: ViewAsSessionRow | null) {
    const repo: any = {
      findSupportSessionForViewAs: jest.fn(async () => session),
      findActiveUser: jest.fn(async () => null),
    };
    return { s: new JwtStrategy(new ConfigService({ JWT_ACCESS_SECRET: 'x'.repeat(32) }), repo, {} as any), repo };
  }

  it('refuses the token once the session has ended, before loading the user', async () => {
    const { s, repo } = strategy({ ...active, status: 'ENDED' });
    await expect(s.validate({ ...claims, sid: 's1' })).rejects.toMatchObject({ response: expect.objectContaining({ code: 'SUPPORT_SESSION_ENDED' }) });
    expect(repo.findActiveUser).not.toHaveBeenCalled();
  });

  it('refuses an older view-as token without a session id', async () => {
    const { s } = strategy({ ...active, endsAt: new Date(Date.now() + 60_000) });
    await expect(s.validate(claims)).rejects.toMatchObject({ response: expect.objectContaining({ code: 'SUPPORT_SESSION_ENDED' }) });
  });

  it('lets an active session through to the normal user checks', async () => {
    const { s, repo } = strategy({ ...active, endsAt: new Date(Date.now() + 60_000) });
    await expect(s.validate({ ...claims, sid: 's1' })).rejects.toThrow('Invalid or revoked token');
    expect(repo.findActiveUser).toHaveBeenCalledWith('u1');
  });
});
