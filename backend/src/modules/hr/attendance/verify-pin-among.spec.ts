import * as bcrypt from 'bcrypt';
import { AuthService } from '../../auth/auth.service';
import { codeOf } from './attendance-test-kit';

/** AuthService.verifyPinAmong (Phase 8 H-C): which candidate owns the PIN, with the same lockout as pinLogin. */
function setup(pins: Record<string, { pin: string; failedAttempts?: number; lockedUntil?: Date | null }>) {
  const rows = new Map(
    Object.entries(pins).map(([userId, p]) => [userId, { userId, pinHash: bcrypt.hashSync(p.pin, 4), failedAttempts: p.failedAttempts ?? 0, lockedUntil: p.lockedUntil ?? null }]),
  );
  const repo = {
    findStaffPin: jest.fn(async (userId: string) => rows.get(userId) ?? null),
    updateStaffPin: jest.fn(async (userId: string, data: any) => Object.assign(rows.get(userId)!, data)),
  };
  const service = new AuthService(repo as any, null as any, null as any, null as any, null as any);
  return { service, repo, rows };
}

describe('AuthService.verifyPinAmong', () => {
  it('returns the candidate whose PIN matches (not necessarily the signed-in user)', async () => {
    const { service } = setup({ pos: { pin: '1111' }, meera: { pin: '1357' }, arun: { pin: '2468' } });
    expect(await service.verifyPinAmong('pos', '2468', ['pos', 'meera', 'arun'])).toBe('arun');
    expect(await service.verifyPinAmong('pos', '1357', ['meera', 'arun'])).toBe('meera');
  });

  it('two people with the same PIN: PIN_AMBIGUOUS with both, and a single candidate then resolves it', async () => {
    const { service } = setup({ pos: { pin: '1111' }, meera: { pin: '1357' }, lena: { pin: '1357' } });
    const err = await service.verifyPinAmong('pos', '1357', ['pos', 'meera', 'lena']).catch((e) => e);
    expect(err.getStatus()).toBe(409);
    expect(err.getResponse()).toMatchObject({ code: 'PIN_AMBIGUOUS', details: { candidateUserIds: ['meera', 'lena'] } });
    expect(await service.verifyPinAmong('pos', '1357', ['lena'])).toBe('lena');
  });

  it('resets the failed attempts of the PIN owner on success', async () => {
    const { service, rows } = setup({ pos: { pin: '1111' }, meera: { pin: '1357', failedAttempts: 2 } });
    await service.verifyPinAmong('pos', '1357', ['meera']);
    expect(rows.get('meera')!.failedAttempts).toBe(0);
  });

  it('counts wrong PINs against the signed-in user and locks on the third for 5 minutes', async () => {
    const { service, rows } = setup({ pos: { pin: '1111' }, meera: { pin: '1357' } });
    const first = await codeOf(service.verifyPinAmong('pos', '0000', ['meera']));
    expect(first).toMatchObject({ status: 401, code: 'PIN_INVALID', details: { attemptsLeft: 2 } });
    const second = await codeOf(service.verifyPinAmong('pos', '0000', ['meera']));
    expect(second.details).toMatchObject({ attemptsLeft: 1 });
    const third = await codeOf(service.verifyPinAmong('pos', '0000', ['meera']));
    expect(third).toMatchObject({ status: 423, code: 'PIN_LOCKED' });
    expect(new Date(third.details.lockedUntil).getTime()).toBeGreaterThan(Date.now() + 4 * 60_000);
    expect(rows.get('pos')!.failedAttempts).toBe(3);
    expect(rows.get('meera')!.failedAttempts).toBe(0);
  });

  it('refuses everything while the signed-in user is locked, even with a right PIN', async () => {
    const { service } = setup({ pos: { pin: '1111', lockedUntil: new Date(Date.now() + 60_000) }, meera: { pin: '1357' } });
    expect((await codeOf(service.verifyPinAmong('pos', '1357', ['meera']))).code).toBe('PIN_LOCKED');
  });

  it('skips a candidate that is locked and starts a fresh cycle after an expired lock', async () => {
    const { service, rows } = setup({
      pos: { pin: '1111', failedAttempts: 3, lockedUntil: new Date(Date.now() - 1000) },
      meera: { pin: '1357', lockedUntil: new Date(Date.now() + 60_000) },
    });
    const r = await codeOf(service.verifyPinAmong('pos', '1357', ['meera']));
    expect(r).toMatchObject({ code: 'PIN_INVALID', details: { attemptsLeft: 2 } });
    expect(rows.get('pos')!.failedAttempts).toBe(1);
  });

  it('is PIN_INVALID when the signed-in user has no PIN record and nobody matches', async () => {
    const { service } = setup({ meera: { pin: '1357' } });
    expect((await codeOf(service.verifyPinAmong('pos', '0000', ['meera']))).code).toBe('PIN_INVALID');
  });
});
