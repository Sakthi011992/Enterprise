import 'reflect-metadata';
import { Reflector } from '@nestjs/core';
import { CAN_KEY } from '../../common/decorators/can.decorator';
import { clearOutletOwnershipCache, COMPANY_SCOPE_KEY, FranchiseScopeGuard } from '../../common/guards/franchise-scope.guard';
import { HoController } from '../ho/ho.controller';
import { FranchiseController } from './franchise.controller';

const meta = (key: string, target: object) => Reflect.getMetadata(key, target);

function ctxFor(controller: { prototype: any }, handler: string, outletId: string) {
  const cls = controller as any;
  return {
    getHandler: () => cls.prototype[handler],
    getClass: () => cls,
    switchToHttp: () => ({ getRequest: () => ({ user: { outletId } }) }),
  } as any;
}

const guard = (ownership: 'FRANCHISE' | 'COMPANY_OWNED') =>
  new FranchiseScopeGuard(new Reflector(), { ownershipOf: async () => ownership } as any);

const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
    return null;
  } catch (e) {
    return (e as any).getResponse().code as string;
  }
};

beforeEach(() => clearOutletOwnershipCache());

describe('FRANCHISE_SCOPE on head office', () => {
  it('marks the whole HoController company-scope', () => {
    expect(meta(COMPANY_SCOPE_KEY, HoController)).toBe(true);
  });

  it('refuses every /ho route for a signed-in franchise outlet', async () => {
    const g = guard('FRANCHISE');
    for (const h of ['outlets', 'summary', 'salesByHour', 'topProducts', 'dayClose', 'alerts', 'approvals', 'decide', 'export']) {
      expect(await codeOf(g.canActivate(ctxFor(HoController, h, `pol-${h}`)))).toBe('FRANCHISE_SCOPE');
    }
  });

  it('lets a company outlet through', async () => {
    expect(await guard('COMPANY_OWNED').canActivate(ctxFor(HoController, 'summary', 'main'))).toBe(true);
  });

  it('needs ho.view, and EDIT for deciding', () => {
    expect(meta(CAN_KEY, HoController)).toEqual({ key: 'ho.view', min: 'VIEW' });
    expect(meta(CAN_KEY, HoController.prototype.decide)).toEqual({ key: 'ho.view', min: 'EDIT' });
  });
});

describe('FRANCHISE_SCOPE on franchise statements', () => {
  const writes = ['preview', 'create', 'issue', 'voidStatement', 'createReceipt'];
  const reads = ['list', 'get', 'pdf', 'receipts', 'account'];

  it('company-scopes every write and nothing else', () => {
    for (const h of writes) expect(meta(COMPANY_SCOPE_KEY, (FranchiseController.prototype as any)[h])).toBe(true);
    for (const h of reads) expect(meta(COMPANY_SCOPE_KEY, (FranchiseController.prototype as any)[h])).toBeUndefined();
  });

  it('a franchise session is refused on writes and allowed to read its own statements', async () => {
    const g = guard('FRANCHISE');
    for (const h of writes) expect(await codeOf(g.canActivate(ctxFor(FranchiseController, h, `pol-w-${h}`)))).toBe('FRANCHISE_SCOPE');
    for (const h of reads) expect(await g.canActivate(ctxFor(FranchiseController, h, `pol-r-${h}`))).toBe(true);
  });

  it('writes need franchise.manage EDIT, reads VIEW', () => {
    expect(meta(CAN_KEY, FranchiseController)).toEqual({ key: 'franchise.manage', min: 'VIEW' });
    for (const h of writes) expect(meta(CAN_KEY, (FranchiseController.prototype as any)[h])).toEqual({ key: 'franchise.manage', min: 'EDIT' });
  });
});
