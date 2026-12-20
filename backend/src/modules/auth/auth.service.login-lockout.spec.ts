/**
 * Password sign-in lockout: five wrong passwords lock a username for 15 minutes.
 * Security hardening before selling (Dec 2026).
 */
import * as bcrypt from 'bcrypt';
import { AuthService } from './auth.service';

const HASH = bcrypt.hashSync('Right-password-1', 4);

function setup() {
  const user = { id: 'u1', tenantId: 't1', isActive: true, deletedAt: null, passwordHash: HASH, tenant: { isActive: true } };
  const repo: any = { findUserByUsername: jest.fn(async (name: string) => (name === 'cashier1' ? user : null)) };
  const svc = new AuthService(repo, {} as any, {} as any, {} as any, {} as any);
  let now = Date.parse('2026-12-20T10:00:00Z');
  svc.clock = () => new Date(now);
  jest.spyOn(svc, 'completeLogin').mockResolvedValue({ ok: true } as any);
  return { svc, repo, advance: (ms: number) => (now += ms) };
}

async function codeOf(p: Promise<unknown>) {
  try {
    await p;
    return 'ok';
  } catch (e: any) {
    return `${e.getStatus()} ${e.getResponse().code}`;
  }
}

describe('AuthService.login lockout', () => {
  it('signs in with the right password', async () => {
    const s = setup();
    expect(await s.svc.login('cashier1', 'Right-password-1')).toEqual({ ok: true });
  });

  it('locks the username after five wrong passwords, even for the right one, until 15 minutes pass', async () => {
    const s = setup();
    for (let i = 0; i < 4; i++) expect(await codeOf(s.svc.login('cashier1', 'wrong'))).toBe('401 INVALID_CREDENTIALS');
    expect(await codeOf(s.svc.login('cashier1', 'wrong'))).toBe('429 TOO_MANY_ATTEMPTS');
    expect(await codeOf(s.svc.login('cashier1', 'Right-password-1'))).toBe('429 TOO_MANY_ATTEMPTS');
    s.advance(15 * 60_000 + 1);
    expect(await s.svc.login('cashier1', 'Right-password-1')).toEqual({ ok: true });
  });

  it('a successful sign-in clears earlier failures', async () => {
    const s = setup();
    for (let i = 0; i < 4; i++) await codeOf(s.svc.login('cashier1', 'wrong'));
    await s.svc.login('cashier1', 'Right-password-1');
    expect(await codeOf(s.svc.login('cashier1', 'wrong'))).toBe('401 INVALID_CREDENTIALS');
  });

  it('counts unknown usernames the same way, and does not lock other users', async () => {
    const s = setup();
    for (let i = 0; i < 4; i++) expect(await codeOf(s.svc.login('nobody', 'x'))).toBe('401 INVALID_CREDENTIALS');
    expect(await codeOf(s.svc.login('nobody', 'x'))).toBe('429 TOO_MANY_ATTEMPTS');
    expect(await s.svc.login('cashier1', 'Right-password-1')).toEqual({ ok: true });
  });
});
