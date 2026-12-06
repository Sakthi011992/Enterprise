import { ExecutionContext, HttpException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { Public } from '../decorators/public.decorator';
import { CompanyScope, FranchiseScopeGuard, clearOutletOwnershipCache } from './franchise-scope.guard';

class Routes {
  @CompanyScope()
  companyWrite() {}

  open() {}

  @Public()
  @CompanyScope()
  publicCompany() {}
}

@CompanyScope()
class CompanyController {
  anything() {}
}

function ctx(handler: () => void, cls: new () => unknown, user?: unknown): ExecutionContext {
  return {
    getHandler: () => handler,
    getClass: () => cls,
    switchToHttp: () => ({ getRequest: () => ({ user }) }),
  } as unknown as ExecutionContext;
}

function setup(ownership: Record<string, 'COMPANY_OWNED' | 'FRANCHISE' | null>) {
  const repo = { ownershipOf: jest.fn(async (id: string) => ownership[id] ?? null) };
  return { repo, guard: new FranchiseScopeGuard(new Reflector(), repo as any) };
}

async function failure(p: Promise<unknown>): Promise<{ status: number; body: any }> {
  try {
    await p;
  } catch (err) {
    return { status: (err as HttpException).getStatus(), body: (err as HttpException).getResponse() };
  }
  throw new Error('expected the guard to throw');
}

describe('FranchiseScopeGuard', () => {
  beforeEach(() => {
    clearOutletOwnershipCache();
    jest.useRealTimers();
  });

  it('refuses a franchise session on a @CompanyScope route with 403 FRANCHISE_SCOPE', async () => {
    const { guard } = setup({ pol: 'FRANCHISE' });
    const err = await failure(guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, { outletId: 'pol' })));
    expect(err.status).toBe(403);
    expect(err.body.code).toBe('FRANCHISE_SCOPE');
    expect(err.body.message).toBe('Signed in at a franchise outlet, you can only work on that outlet.');
  });

  it('lets a company-owned outlet through', async () => {
    const { guard } = setup({ main: 'COMPANY_OWNED' });
    await expect(guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, { outletId: 'main' }))).resolves.toBe(true);
  });

  it('lets an unknown outlet through (nothing to restrict)', async () => {
    const { guard } = setup({});
    await expect(guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, { outletId: 'ghost' }))).resolves.toBe(true);
  });

  it('does not look anything up on routes without @CompanyScope', async () => {
    const { guard, repo } = setup({ pol: 'FRANCHISE' });
    await expect(guard.canActivate(ctx(Routes.prototype.open, Routes, { outletId: 'pol' }))).resolves.toBe(true);
    expect(repo.ownershipOf).not.toHaveBeenCalled();
  });

  it('honours @CompanyScope on the controller class', async () => {
    const { guard } = setup({ pol: 'FRANCHISE' });
    const err = await failure(guard.canActivate(ctx(CompanyController.prototype.anything, CompanyController, { outletId: 'pol' })));
    expect(err.body.code).toBe('FRANCHISE_SCOPE');
  });

  it('skips @Public routes', async () => {
    const { guard, repo } = setup({ pol: 'FRANCHISE' });
    await expect(guard.canActivate(ctx(Routes.prototype.publicCompany, Routes, { outletId: 'pol' }))).resolves.toBe(true);
    expect(repo.ownershipOf).not.toHaveBeenCalled();
  });

  it('leaves unauthenticated callers to the other guards', async () => {
    const { guard, repo } = setup({});
    await expect(guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, undefined))).resolves.toBe(true);
    await expect(guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, {}))).resolves.toBe(true);
    expect(repo.ownershipOf).not.toHaveBeenCalled();
  });

  it('caches ownership per outlet for 60 s', async () => {
    jest.useFakeTimers().setSystemTime(new Date('2026-12-06T10:00:00Z'));
    const { guard, repo } = setup({ main: 'COMPANY_OWNED', pol: 'FRANCHISE' });
    const call = (outletId: string) => guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, { outletId })).catch(() => false);
    await call('main');
    await call('main');
    await call('pol');
    expect(repo.ownershipOf).toHaveBeenCalledTimes(2);
    jest.setSystemTime(new Date('2026-12-06T10:00:59Z'));
    await call('main');
    expect(repo.ownershipOf).toHaveBeenCalledTimes(2);
    jest.setSystemTime(new Date('2026-12-06T10:01:01Z'));
    await call('main');
    expect(repo.ownershipOf).toHaveBeenCalledTimes(3);
  });

  it('clearOutletOwnershipCache(id) forgets one outlet, with no argument all of them', async () => {
    const ownership: Record<string, 'COMPANY_OWNED' | 'FRANCHISE'> = { a: 'COMPANY_OWNED', b: 'COMPANY_OWNED' };
    const { guard, repo } = setup(ownership);
    const call = (outletId: string) => guard.canActivate(ctx(Routes.prototype.companyWrite, Routes, { outletId })).catch(() => false);
    await call('a');
    await call('b');
    expect(repo.ownershipOf).toHaveBeenCalledTimes(2);

    ownership.a = 'FRANCHISE'; // the outlet was converted
    await expect(call('a')).resolves.toBe(true); // still cached
    clearOutletOwnershipCache('a');
    await expect(call('a')).resolves.toBe(false);
    expect(repo.ownershipOf).toHaveBeenCalledTimes(3);
    await call('b'); // untouched by the targeted clear
    expect(repo.ownershipOf).toHaveBeenCalledTimes(3);

    clearOutletOwnershipCache();
    await call('b');
    expect(repo.ownershipOf).toHaveBeenCalledTimes(4);
  });
});
