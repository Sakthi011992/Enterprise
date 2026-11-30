import { BadRequestException } from '@nestjs/common';
import { LoginMethod } from '@prisma/client';
import { LoginMethodService } from './login-method.service';
import { LoginMethodRepository } from './login-method.repository';

function setup(rows: { method: LoginMethod; enabled: boolean }[]) {
  const repo = {
    findAll: jest.fn(async () => rows),
    findOne: jest.fn(async (method: LoginMethod) => rows.find((r) => r.method === method) ?? null),
    upsert: jest.fn(),
  };
  return new LoginMethodService(repo as unknown as LoginMethodRepository);
}

describe('LoginMethodService.assertEnabled', () => {
  it('passes when STATIC is enabled', async () => {
    const svc = setup([{ method: LoginMethod.STATIC, enabled: true }]);
    await expect(svc.assertEnabled(LoginMethod.STATIC)).resolves.toBeUndefined();
  });

  it('rejects when STATIC is explicitly disabled', async () => {
    const svc = setup([{ method: LoginMethod.STATIC, enabled: false }]);
    await expect(svc.assertEnabled(LoginMethod.STATIC)).rejects.toBeInstanceOf(BadRequestException);
  });

  it('treats a missing STATIC row as enabled', async () => {
    const svc = setup([]);
    await expect(svc.assertEnabled(LoginMethod.STATIC)).resolves.toBeUndefined();
  });

  it('keeps a missing GOOGLE row disabled', async () => {
    const svc = setup([]);
    await expect(svc.assertEnabled(LoginMethod.GOOGLE)).rejects.toBeInstanceOf(BadRequestException);
  });
});

describe('LoginMethodService status reporting', () => {
  it('reports STATIC as enabled when its row is missing, matching enforcement', async () => {
    const svc = setup([]);
    expect(await svc.getEnabled()).toEqual([LoginMethod.STATIC]);
    expect(await svc.getAll()).toEqual(
      expect.arrayContaining([
        { method: LoginMethod.STATIC, enabled: true },
        { method: LoginMethod.GOOGLE, enabled: false },
      ]),
    );
  });

  it('does not report a disabled STATIC row as enabled', async () => {
    const svc = setup([{ method: LoginMethod.STATIC, enabled: false }, { method: LoginMethod.GOOGLE, enabled: true }]);
    expect(await svc.getEnabled()).toEqual([LoginMethod.GOOGLE]);
  });
});
