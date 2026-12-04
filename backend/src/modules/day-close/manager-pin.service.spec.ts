import { HttpException } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { ManagerPinService } from './manager-pin.service';

const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string; details?: Record<string, unknown> };
const auth = { userId: 'cashier', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function build(pins: Record<string, { pin: string; failedAttempts?: number; lockedUntil?: Date | null }>, levels: Record<string, string>) {
  const rows = new Map(
    Object.entries(pins).map(([id, p]) => [id, { userId: id, pinHash: bcrypt.hashSync(p.pin, 4), failedAttempts: p.failedAttempts ?? 0, lockedUntil: p.lockedUntil ?? null }]),
  );
  const repo: any = { outletStaff: jest.fn(async () => Object.keys(levels).map((u) => ({ userId: u, personaId: `p-${u}` }))) };
  const authRepo: any = {
    findStaffPin: jest.fn(async (id: string) => rows.get(id) ?? null),
    updateStaffPin: jest.fn(async (id: string, data: any) => Object.assign(rows.get(id) as object, data)),
  };
  const permissions: any = {
    forPersona: jest.fn(async (personaId: string) => ({ 'reports.view': { level: levels[personaId.slice(2)] ?? 'NONE', limit: null } })),
  };
  return { svc: new ManagerPinService(repo, authRepo, permissions), authRepo, rows };
}

describe('ManagerPinService', () => {
  it('matches the PIN of a user who holds the permission at EDIT or above', async () => {
    const { svc } = build({ mgr: { pin: '4321' }, cashier: { pin: '1111' } }, { mgr: 'EDIT', cashier: 'LIMITED' });

    expect(await svc.verifyManager(auth, '4321', 'reports.view', 'EDIT')).toBe('mgr');
  });

  it('does not accept the PIN of a user without the permission', async () => {
    const { svc } = build({ mgr: { pin: '4321' }, cashier: { pin: '1111' } }, { mgr: 'EDIT', cashier: 'LIMITED' });

    const err = await svc.verifyManager(auth, '1111', 'reports.view', 'EDIT').catch((e) => e);

    expect(codeOf(err)).toMatchObject({ code: 'PIN_INVALID', details: { attemptsLeft: 2 } });
  });

  it('counts wrong tries on the signed-in user and locks after three', async () => {
    const { svc, rows } = build({ cashier: { pin: '1111' }, mgr: { pin: '4321' } }, { mgr: 'EDIT', cashier: 'LIMITED' });

    await svc.verifyManager(auth, '0000', 'reports.view').catch(() => undefined);
    await svc.verifyManager(auth, '0000', 'reports.view').catch(() => undefined);
    const third = await svc.verifyManager(auth, '0000', 'reports.view').catch((e) => e);

    expect(codeOf(third).code).toBe('PIN_LOCKED');
    expect(rows.get('cashier')?.lockedUntil).toBeInstanceOf(Date);
    // While locked even the right PIN is refused.
    expect(codeOf(await svc.verifyManager(auth, '4321', 'reports.view').catch((e) => e)).code).toBe('PIN_LOCKED');
  });

  it('resets the failed counter on success', async () => {
    const { svc, authRepo } = build({ cashier: { pin: '1111', failedAttempts: 2 }, mgr: { pin: '4321' } }, { mgr: 'EDIT', cashier: 'EDIT' });

    expect(await svc.verifyManager(auth, '1111', 'reports.view')).toBe('cashier');
    expect(authRepo.updateStaffPin).toHaveBeenCalledWith('cashier', { failedAttempts: 0, lockedUntil: null });
  });

  it('verifySelf checks only the signed-in user', async () => {
    const { svc } = build({ cashier: { pin: '1111' }, mgr: { pin: '4321' } }, { mgr: 'EDIT', cashier: 'EDIT' });

    expect(await svc.verifySelf(auth, '1111')).toBe('cashier');
    expect(codeOf(await svc.verifySelf(auth, '4321').catch((e) => e)).code).toBe('PIN_INVALID');
  });
});
