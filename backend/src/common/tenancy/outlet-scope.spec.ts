import { HttpException } from '@nestjs/common';
import { OutletScopeService, intersectOutletIds, isCompanyBook } from './outlet-scope';

function codeOf(fn: () => unknown): { status: number; code: string } {
  try {
    fn();
  } catch (err) {
    return { status: (err as HttpException).getStatus(), code: ((err as HttpException).getResponse() as any).code };
  }
  throw new Error('expected a throw');
}

describe('intersectOutletIds', () => {
  const mine = ['main', 'roof', 'ck'];

  it('returns everything accessible when nothing is requested', () => {
    expect(intersectOutletIds(mine)).toEqual(mine);
    expect(intersectOutletIds(mine, undefined)).toEqual(mine);
    expect(intersectOutletIds(mine, null)).toEqual(mine);
    expect(intersectOutletIds(mine, [])).toEqual(mine);
    expect(intersectOutletIds(mine, ['', '  '])).toEqual(mine);
  });

  it('returns a copy, not the caller scope itself', () => {
    expect(intersectOutletIds(mine)).not.toBe(mine);
  });

  it('narrows to the requested outlets the caller can see, in the requested order', () => {
    expect(intersectOutletIds(mine, ['roof', 'main'])).toEqual(['roof', 'main']);
  });

  it('drops outlets the caller cannot see and duplicates', () => {
    expect(intersectOutletIds(mine, ['roof', 'pol', 'roof', ' main '])).toEqual(['roof', 'main']);
  });

  it('403 OUTLET_SCOPE when none of the requested outlets is accessible', () => {
    expect(codeOf(() => intersectOutletIds(mine, ['pol']))).toEqual({ status: 403, code: 'OUTLET_SCOPE' });
  });

  it('403 OUTLET_SCOPE when the caller has no outlets at all', () => {
    expect(codeOf(() => intersectOutletIds([]))).toEqual({ status: 403, code: 'OUTLET_SCOPE' });
    expect(codeOf(() => intersectOutletIds([], ['main']))).toEqual({ status: 403, code: 'OUTLET_SCOPE' });
  });
});

describe('OutletScopeService', () => {
  const auth = { userId: 'u1', tenantId: 't1' };
  const build = (ids: string[]) => {
    const repo = { accessibleOutletIds: jest.fn(async () => ids) };
    return { repo, svc: new OutletScopeService(repo as any) };
  };

  it('hoScope asks for the user\'s active outlets in the tenant', async () => {
    const { svc, repo } = build(['main', 'roof']);
    await expect(svc.hoScope(auth)).resolves.toEqual(['main', 'roof']);
    expect(repo.accessibleOutletIds).toHaveBeenCalledWith('u1', 't1');
  });

  it('resolveOutletIds intersects with the scope', async () => {
    const { svc } = build(['main', 'roof']);
    await expect(svc.resolveOutletIds(auth, ['roof', 'pol'])).resolves.toEqual(['roof']);
    await expect(svc.resolveOutletIds(auth)).resolves.toEqual(['main', 'roof']);
  });

  it('resolveOutletIds refuses an empty intersection', async () => {
    const { svc } = build(['main']);
    await expect(svc.resolveOutletIds(auth, ['pol'])).rejects.toMatchObject({ status: 403 });
  });
});

describe('isCompanyBook (re-exported)', () => {
  it('is the same rule as the math module', () => {
    expect(isCompanyBook(null)).toBe(true);
    expect(isCompanyBook('COMPANY_OWNED')).toBe(true);
    expect(isCompanyBook('FRANCHISE')).toBe(false);
  });
});
