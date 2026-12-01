import { HttpException } from '@nestjs/common';
import { AccountingConfigService } from './accounting-config.service';
import { DEFAULT_ACCOUNTING_CONFIG, accountingWithDefaults } from './accounting-config.types';
import { UpdateAccountingConfigDto } from './dto/accounting-config.dto';

const auth = { tenantId: 't1', userId: 'riya' };
const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return { status: (e as HttpException).getStatus(), code: ((e as HttpException).getResponse() as any).code };
  }
  throw new Error('expected failure');
};

const ACCOUNTS: Record<string, any> = {
  inc1: { id: 'inc1', code: '4100', name: 'Food sales', type: 'INCOME', isGroup: false, active: true, systemKey: 'SALES_FOOD', parentId: null },
  inc2: { id: 'inc2', code: '4200', name: 'Liquor sales', type: 'INCOME', isGroup: false, active: true, systemKey: 'SALES_LIQUOR', parentId: null },
  incGroup: { id: 'incGroup', code: '4000', name: 'Income', type: 'INCOME', isGroup: true, active: true, systemKey: null, parentId: null },
  incOff: { id: 'incOff', code: '4999', name: 'Old', type: 'INCOME', isGroup: false, active: false, systemKey: null, parentId: null },
  exp1: { id: 'exp1', code: '6010', name: 'Utilities', type: 'EXPENSE', isGroup: false, active: true, systemKey: 'EXP_UTILITIES', parentId: null },
  exp2: { id: 'exp2', code: '6020', name: 'Rent', type: 'EXPENSE', isGroup: false, active: true, systemKey: 'EXP_RENT', parentId: null },
  asset: { id: 'asset', code: '1010', name: 'Cash', type: 'ASSET', isGroup: false, active: true, systemKey: 'CASH', parentId: null },
};

function setup(initial: any = null) {
  let row: any = initial;
  const calls = { find: 0, upsert: [] as any[] };
  const repo: any = {
    findConfig: async () => {
      calls.find++;
      return row;
    },
    upsertConfig: async (tenantId: string, config: any, updatedById: string | null) => {
      calls.upsert.push({ tenantId, config, updatedById });
      row = { tenantId, config, updatedById, updatedAt: new Date() };
      return row;
    },
    accountsByIds: async (_t: string, ids: string[]) => ids.flatMap((id) => (ACCOUNTS[id] ? [ACCOUNTS[id]] : [])),
    existingTaxClassIds: async (_t: string, ids: string[]) => ids.filter((id) => id.startsWith('tc-')),
  };
  return { svc: new AccountingConfigService(repo), calls, row: () => row };
}

const fullDto = (mutate: (d: any) => void = () => undefined): UpdateAccountingConfigDto => {
  const d = JSON.parse(JSON.stringify(DEFAULT_ACCOUNTING_CONFIG));
  d.expenseCategories = [
    { key: 'utilities', name: 'Utilities', accountId: 'exp1' },
    { key: 'rent', name: 'Rent', accountId: 'exp2' },
  ];
  mutate(d);
  return d as UpdateAccountingConfigDto;
};

describe('accountingWithDefaults', () => {
  it('returns the defaults for junk and for nothing', () => {
    expect(accountingWithDefaults(null)).toEqual(DEFAULT_ACCOUNTING_CONFIG);
    expect(accountingWithDefaults('x')).toEqual(DEFAULT_ACCOUNTING_CONFIG);
    expect(accountingWithDefaults([])).toEqual(DEFAULT_ACCOUNTING_CONFIG);
    expect(accountingWithDefaults({ financialYearStartMonth: 'April', tally: 5 })).toEqual(DEFAULT_ACCOUNTING_CONFIG);
  });

  it('has the documented defaults', () => {
    const d = DEFAULT_ACCOUNTING_CONFIG;
    expect(d.financialYearStartMonth).toBe(4);
    expect(d.defaultPaymentTermsDays).toBe(30);
    expect(d.lockRequiresPin).toBe(true);
    expect(d.cashDifferenceTolerance).toBe(0);
    expect(d.cardFeeAccountKey).toBe('BANK_CHARGES');
    expect(d.tally.salesVoucherType).toBe('Sales');
    expect(d.tally.purchaseVoucherType).toBe('Purchase');
    expect(d.expenseCategories.map((c) => c.key)).toEqual([
      'utilities', 'rent', 'salaries_advance', 'repairs', 'petty_cash', 'marketing', 'licences', 'consumables', 'other',
    ]);
  });

  it('merges a partial stored row over the defaults', () => {
    const v = accountingWithDefaults({ defaultPaymentTermsDays: 15, tally: { companyName: 'Pegs' }, revenueAccountByTaxClass: { a: 'x', b: 5, c: '' } });
    expect(v.defaultPaymentTermsDays).toBe(15);
    expect(v.financialYearStartMonth).toBe(4);
    expect(v.tally).toEqual({ companyName: 'Pegs', salesVoucherType: 'Sales', purchaseVoucherType: 'Purchase' });
    expect(v.revenueAccountByTaxClass).toEqual({ a: 'x' });
    expect(v.expenseCategories.length).toBe(9);
  });

  it('keeps stored categories, drops malformed ones, and fixes the card fee key', () => {
    const v = accountingWithDefaults({
      cardFeeAccountKey: 'SOMETHING_ELSE',
      expenseCategories: [{ key: 'a', name: 'A', accountId: 'x' }, { key: 5 }, { name: 'no key' }, { key: 'b', name: 'B' }],
    });
    expect(v.expenseCategories).toEqual([{ key: 'a', name: 'A', accountId: 'x' }, { key: 'b', name: 'B', accountId: '' }]);
    expect(v.cardFeeAccountKey).toBe('BANK_CHARGES');
  });

  it('does not share default objects with callers', () => {
    const v = accountingWithDefaults(null);
    v.expenseCategories[0].name = 'changed';
    v.tally.companyName = 'changed';
    expect(DEFAULT_ACCOUNTING_CONFIG.expenseCategories[0].name).toBe('Utilities');
    expect(DEFAULT_ACCOUNTING_CONFIG.tally.companyName).toBe('');
  });
});

describe('AccountingConfigService', () => {
  it('returns the defaults when the tenant has no row', async () => {
    const { svc } = setup(null);
    expect(await svc.get('t1')).toEqual(DEFAULT_ACCOUNTING_CONFIG);
  });

  it('caches reads for a short time and invalidates on save', async () => {
    const { svc, calls } = setup(null);
    await svc.get('t1');
    await svc.get('t1');
    expect(calls.find).toBe(1);
    await svc.update(fullDto((d) => (d.defaultPaymentTermsDays = 7)), auth);
    expect((await svc.get('t1')).defaultPaymentTermsDays).toBe(7);
    expect(calls.find).toBe(2);
  });

  it('PUT saves the full object and records who saved it', async () => {
    const { svc, calls, row } = setup(null);
    const v = await svc.update(
      fullDto((d) => {
        d.revenueAccountByTaxClass = { 'tc-food': 'inc1', 'tc-liquor': 'inc2' };
        d.tally.companyName = '  Pegs & Bottles  ';
      }),
      auth,
    );
    expect(v.revenueAccountByTaxClass).toEqual({ 'tc-food': 'inc1', 'tc-liquor': 'inc2' });
    expect(v.tally.companyName).toBe('Pegs & Bottles');
    expect(calls.upsert.length).toBe(1);
    expect(calls.upsert[0].updatedById).toBe('riya');
    expect(row().config).toEqual(v);
  });

  it('falls back to a null updater', async () => {
    const { svc, calls } = setup(null);
    await svc.update(fullDto(), { tenantId: 't1', userId: undefined as any });
    expect(calls.upsert[0].updatedById).toBeNull();
  });

  it('rejects duplicate category keys', async () => {
    const { svc, calls } = setup(null);
    expect(await codeOf(svc.update(fullDto((d) => (d.expenseCategories[1].key = 'utilities')), auth))).toEqual({
      status: 400,
      code: 'ACCOUNTING_CONFIG_INVALID',
    });
    expect(calls.upsert.length).toBe(0);
  });

  it('rejects a blank category name or Tally voucher type', async () => {
    const { svc } = setup(null);
    expect((await codeOf(svc.update(fullDto((d) => (d.expenseCategories[0].name = '   ')), auth))).code).toBe('ACCOUNTING_CONFIG_INVALID');
    expect((await codeOf(svc.update(fullDto((d) => (d.tally.salesVoucherType = ' ')), auth))).code).toBe('ACCOUNTING_CONFIG_INVALID');
  });

  it('rejects a category that does not post to an active EXPENSE account', async () => {
    const { svc } = setup(null);
    for (const accountId of ['asset', 'inc1', 'nope']) {
      expect((await codeOf(svc.update(fullDto((d) => (d.expenseCategories[0].accountId = accountId)), auth))).code).toBe(
        'ACCOUNTING_CONFIG_INVALID',
      );
    }
  });

  it('rejects a revenue mapping to a group, inactive, wrong-type or unknown account', async () => {
    const { svc } = setup(null);
    for (const accountId of ['incGroup', 'incOff', 'exp1', 'nope', '']) {
      expect(
        (await codeOf(svc.update(fullDto((d) => (d.revenueAccountByTaxClass = { 'tc-food': accountId })), auth))).code,
      ).toBe('ACCOUNTING_CONFIG_INVALID');
    }
  });

  it('rejects a revenue mapping for an unknown tax class', async () => {
    const { svc } = setup(null);
    expect(
      (await codeOf(svc.update(fullDto((d) => (d.revenueAccountByTaxClass = { ghost: 'inc1' })), auth))).code,
    ).toBe('ACCOUNTING_CONFIG_INVALID');
  });

  it('always stores the fixed card fee key', async () => {
    const { svc } = setup(null);
    const v = await svc.update(fullDto((d) => (d.cardFeeAccountKey = 'OTHER')), auth);
    expect(v.cardFeeAccountKey).toBe('BANK_CHARGES');
  });
});
