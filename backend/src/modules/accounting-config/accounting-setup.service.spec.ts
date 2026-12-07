import { AccountingSetupService } from './accounting-setup.service';
import { DEFAULT_ACCOUNTING_CONFIG, DEFAULT_EXPENSE_CATEGORIES } from './accounting-config.types';
import { DEFAULT_CHART, SYSTEM_KEYS } from './default-chart';

function setup(opts: { accounts?: any[]; config?: any } = {}) {
  const accounts: any[] = [...(opts.accounts ?? [])];
  let config: any = opts.config ?? null;
  let nextId = 1;
  const calls = { createAccount: 0, upsertConfig: 0 };
  const repo: any = {
    listAccounts: async () => accounts.map((a) => ({ ...a })),
    createAccount: async (data: any) => {
      calls.createAccount++;
      if (accounts.some((a) => a.code === data.code || (data.systemKey && a.systemKey === data.systemKey))) {
        throw new Error('unique violation');
      }
      const row = { id: `a${nextId++}`, active: true, ...data };
      accounts.push(row);
      return row;
    },
    findConfig: async () => (config ? { tenantId: 't1', config } : null),
    upsertConfig: async (_t: string, c: any) => {
      calls.upsertConfig++;
      config = c;
    },
  };
  return { svc: new AccountingSetupService(repo), accounts, calls, config: () => config };
}

describe('default chart', () => {
  it('has unique codes and unique system keys', () => {
    const codes = DEFAULT_CHART.map((d) => d.code);
    expect(new Set(codes).size).toBe(codes.length);
    expect(new Set(SYSTEM_KEYS).size).toBe(SYSTEM_KEYS.length);
  });

  it('defines every parent before its children', () => {
    const seen = new Set<string>();
    for (const d of DEFAULT_CHART) {
      if (d.parentCode) expect(seen.has(d.parentCode)).toBe(true);
      seen.add(d.code);
    }
  });

  it('only groups carry no system key (and every group is a parent or a header)', () => {
    for (const d of DEFAULT_CHART) {
      if (d.isGroup) expect(d.systemKey).toBe(undefined);
      else expect(typeof d.systemKey).toBe('string');
    }
  });

  it('has every system key the posting engine needs', () => {
    const needed = [
      'CASH', 'PETTY_CASH', 'BANK', 'CARD_CLEARING', 'UPI_CLEARING', 'AR_HOUSE', 'INVENTORY_LIQUOR', 'INVENTORY_OTHER',
      'GST_INPUT_CGST', 'GST_INPUT_SGST', 'GST_INPUT_IGST', 'SUSPENSE', 'AP', 'GST_OUTPUT_CGST', 'GST_OUTPUT_SGST',
      'GST_OUTPUT_IGST', 'CUSTOMER_DEPOSITS', 'TIPS_PAYABLE', 'SERVICE_CHARGE', 'LOYALTY_LIABILITY', 'EQUITY', 'OPENING',
      'SALES_FOOD', 'SALES_LIQUOR', 'SALES_BEVERAGE', 'SALES_OTHER', 'DISCOUNTS', 'ROUND_OFF', 'COGS_LIQUOR',
      'COGS_OTHER', 'WASTAGE', 'PURCHASE_RETURNS', 'BANK_CHARGES', 'CASH_SHORT_OVER', 'LOYALTY_EXPENSE',
      ...DEFAULT_EXPENSE_CATEGORIES.map((c) => c.systemKey),
    ];
    for (const k of needed) expect(SYSTEM_KEYS.includes(k)).toBe(true);
  });

  it('has the Phase 9 multi-outlet accounts (docs/phase-9/PLAN.md 2.1)', () => {
    const want: [string, string, string, string][] = [
      ['1070', 'FRANCHISE_RECEIVABLE', 'ASSET', '1000'],
      ['1150', 'INTER_OUTLET_CLEARING', 'ASSET', '1000'],
      ['2080', 'FRANCHISOR_PAYABLE', 'LIABILITY', '2000'],
      ['4980', 'ROYALTY_INCOME', 'INCOME', '4000'],
      ['4985', 'MARKETING_FEE_INCOME', 'INCOME', '4000'],
      ['4990', 'SUPPLY_SALES', 'INCOME', '4000'],
      ['6130', 'EXP_ROYALTY', 'EXPENSE', '6000'],
    ];
    for (const [code, systemKey, type, parentCode] of want) {
      expect(DEFAULT_CHART.find((d) => d.code === code)).toMatchObject({ systemKey, type, parentCode });
    }
  });

  it('has the Phase 10 online-channel accounts (docs/phase-10/PLAN.md 2.1)', () => {
    const want: [string, string, string, string][] = [
      ['1080', 'AGGREGATOR_RECEIVABLE', 'ASSET', '1000'],
      ['1210', 'TDS_RECEIVABLE', 'ASSET', '1000'],
      ['4910', 'DELIVERY_CHARGES', 'INCOME', '4000'],
      ['6140', 'EXP_AGGREGATOR_COMMISSION', 'EXPENSE', '6000'],
      ['6150', 'EXP_AGGREGATOR_OTHER', 'EXPENSE', '6000'],
    ];
    for (const [code, systemKey, type, parentCode] of want) {
      expect(DEFAULT_CHART.find((d) => d.code === code)).toMatchObject({ systemKey, type, parentCode });
    }
  });

  it('types follow the code ranges', () => {
    const typeOf = (code: string) => DEFAULT_CHART.find((d) => d.code === code)!.type;
    expect(typeOf('1010')).toBe('ASSET');
    expect(typeOf('2010')).toBe('LIABILITY');
    expect(typeOf('3010')).toBe('EQUITY');
    expect(typeOf('4950')).toBe('INCOME');
    expect(typeOf('5100')).toBe('EXPENSE');
    expect(typeOf('6110')).toBe('EXPENSE');
  });
});

describe('AccountingSetupService.ensureChart', () => {
  it('creates the whole chart and the config for a new tenant', async () => {
    const { svc, accounts, config } = setup();
    await svc.ensureChart('t1');
    expect(accounts.length).toBe(DEFAULT_CHART.length);
    const byKey = (k: string) => accounts.find((a) => a.systemKey === k);
    const byCode = (c: string) => accounts.find((a) => a.code === c);
    expect(byKey('CASH').parentId).toBe(byCode('1000').id);
    expect(byKey('GST_INPUT_SGST').parentId).toBe(byCode('1200').id);
    expect(byKey('GST_OUTPUT_IGST').parentId).toBe(byCode('2020').id);
    expect(byKey('OPENING').parentId).toBe(byKey('EQUITY').id);
    expect(byKey('SALES_FOOD').parentId).toBe(byCode('4000').id);
    expect(byKey('COGS_LIQUOR').parentId).toBe(null);
    expect(byKey('BANK_CHARGES').parentId).toBe(byCode('6000').id);
    expect(byCode('1000').isGroup).toBe(true);
    expect(byKey('CASH').isGroup).toBe(false);
    expect(byCode('1000').systemKey).toBe(null);
    expect(accounts.every((a) => a.tenantId === 't1')).toBe(true);

    const cfg = config();
    expect(cfg.expenseCategories.length).toBe(9);
    for (const c of cfg.expenseCategories) {
      const sk = DEFAULT_EXPENSE_CATEGORIES.find((d) => d.key === c.key)!.systemKey;
      expect(c.accountId).toBe(byKey(sk).id);
    }
    expect(cfg.revenueAccountByTaxClass).toEqual({});
    expect(cfg.financialYearStartMonth).toBe(DEFAULT_ACCOUNTING_CONFIG.financialYearStartMonth);
  });

  it('is idempotent: a second run (even from a new instance) creates and writes nothing', async () => {
    const first = setup();
    await first.svc.ensureChart('t1');
    const made = first.calls.createAccount;
    const wrote = first.calls.upsertConfig;
    await first.svc.ensureChart('t1');
    expect(first.calls.createAccount).toBe(made);

    const second = setup({ accounts: first.accounts, config: first.config() });
    await second.svc.ensureChart('t1');
    expect(second.calls.createAccount).toBe(0);
    expect(second.calls.upsertConfig).toBe(0);
    expect(wrote).toBe(1);
  });

  it('leaves renamed and renumbered system accounts alone and does not duplicate them', async () => {
    const { svc, accounts } = setup({
      accounts: [{ id: 'x1', tenantId: 't1', code: '4101', name: 'Dining sales', type: 'INCOME', isGroup: false, active: true, systemKey: 'SALES_FOOD', parentId: null }],
    });
    await svc.ensureChart('t1');
    expect(accounts.filter((a) => a.systemKey === 'SALES_FOOD').length).toBe(1);
    expect(accounts.find((a) => a.systemKey === 'SALES_FOOD').name).toBe('Dining sales');
    expect(accounts.length).toBe(DEFAULT_CHART.length);
  });

  it('fills only the missing accounts of a partly seeded tenant', async () => {
    const { svc, accounts, calls } = setup({
      accounts: [
        { id: 'g1', tenantId: 't1', code: '1000', name: 'Current assets', type: 'ASSET', isGroup: true, active: true, systemKey: null, parentId: null },
        { id: 'c1', tenantId: 't1', code: '1010', name: 'Cash in drawer', type: 'ASSET', isGroup: false, active: true, systemKey: 'CASH', parentId: 'g1' },
      ],
    });
    await svc.ensureChart('t1');
    expect(calls.createAccount).toBe(DEFAULT_CHART.length - 2);
    expect(accounts.find((a) => a.systemKey === 'PETTY_CASH').parentId).toBe('g1');
  });

  it('keeps a saved config and only fills blank category accounts', async () => {
    const saved = {
      defaultPaymentTermsDays: 15,
      expenseCategories: [
        { key: 'utilities', name: 'Power & water', accountId: 'custom' },
        { key: 'rent', name: 'Rent', accountId: '' },
        { key: 'mystery', name: 'Mystery', accountId: '' },
      ],
    };
    const { svc, config, accounts } = setup({ config: saved });
    await svc.ensureChart('t1');
    const cfg = config();
    expect(cfg.defaultPaymentTermsDays).toBe(15);
    expect(cfg.expenseCategories[0]).toEqual({ key: 'utilities', name: 'Power & water', accountId: 'custom' });
    expect(cfg.expenseCategories[1].accountId).toBe(accounts.find((a) => a.systemKey === 'EXP_RENT').id);
    expect(cfg.expenseCategories[2].accountId).toBe('');
  });
});
