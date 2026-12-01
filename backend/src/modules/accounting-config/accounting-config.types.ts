/** Per-tenant accounting configuration (docs/phase-7/PLAN.md 2.2). One row per tenant. */

export interface ExpenseCategory {
  key: string;
  name: string;
  /** LedgerAccount id (an EXPENSE account). Empty only before `ensureChart` has run. */
  accountId: string;
}

export interface AccountingConfigValue {
  /** 1 to 12; 4 = April (Indian financial year). */
  financialYearStartMonth: number;
  /** taxClassId to ledger account id (an INCOME account). Fallback when a class is not mapped: systemKey SALES_OTHER. */
  revenueAccountByTaxClass: Record<string, string>;
  expenseCategories: ExpenseCategory[];
  /** Fixed. Card and UPI settlement fees are posted here. */
  cardFeeAccountKey: 'BANK_CHARGES';
  /** Used when a vendor has no payment terms. */
  defaultPaymentTermsDays: number;
  lockRequiresPin: boolean;
  /** Rupees; a day-close cash difference above this needs a reason. */
  cashDifferenceTolerance: number;
  tally: { companyName: string; salesVoucherType: string; purchaseVoucherType: string };
}

/** Default expense categories and the ledger account each one posts to (chart codes: see default-chart.ts). */
export const DEFAULT_EXPENSE_CATEGORIES: readonly { key: string; name: string; systemKey: string }[] = [
  { key: 'utilities', name: 'Utilities', systemKey: 'EXP_UTILITIES' },
  { key: 'rent', name: 'Rent', systemKey: 'EXP_RENT' },
  { key: 'salaries_advance', name: 'Salaries & advances', systemKey: 'EXP_SALARIES_ADVANCE' },
  { key: 'repairs', name: 'Repairs & maintenance', systemKey: 'EXP_REPAIRS' },
  { key: 'petty_cash', name: 'Petty cash', systemKey: 'EXP_PETTY_CASH' },
  { key: 'marketing', name: 'Marketing', systemKey: 'EXP_MARKETING' },
  { key: 'licences', name: 'Licences & fees', systemKey: 'EXP_LICENCES' },
  { key: 'consumables', name: 'Consumables', systemKey: 'EXP_CONSUMABLES' },
  { key: 'other', name: 'Other', systemKey: 'EXP_OTHER' },
];

export const DEFAULT_ACCOUNTING_CONFIG: AccountingConfigValue = {
  financialYearStartMonth: 4,
  revenueAccountByTaxClass: {},
  expenseCategories: DEFAULT_EXPENSE_CATEGORIES.map((c) => ({ key: c.key, name: c.name, accountId: '' })),
  cardFeeAccountKey: 'BANK_CHARGES',
  defaultPaymentTermsDays: 30,
  lockRequiresPin: true,
  cashDifferenceTolerance: 0,
  tally: { companyName: '', salesVoucherType: 'Sales', purchaseVoucherType: 'Purchase' },
};

/**
 * Merges a stored JSON blob over the defaults so older rows get default values for new keys.
 * Junk (wrong types) falls back to the default for that key. `cardFeeAccountKey` is always the fixed value.
 * An empty or missing category list falls back to the default categories (with blank account ids).
 */
export function accountingWithDefaults(raw: unknown): AccountingConfigValue {
  const obj = (v: unknown) => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, any>) : {});
  const r = obj(raw);
  const d = DEFAULT_ACCOUNTING_CONFIG;
  const num = (v: unknown, dflt: number) => (typeof v === 'number' && Number.isFinite(v) ? v : dflt);
  const str = (v: unknown, dflt: string) => (typeof v === 'string' ? v : dflt);

  const mapRaw = obj(r.revenueAccountByTaxClass);
  const revenueAccountByTaxClass: Record<string, string> = {};
  for (const [k, v] of Object.entries(mapRaw)) if (typeof v === 'string' && v) revenueAccountByTaxClass[k] = v;

  const cats = Array.isArray(r.expenseCategories)
    ? (r.expenseCategories as unknown[])
        .map((c) => obj(c))
        .filter((c) => typeof c.key === 'string' && c.key && typeof c.name === 'string')
        .map((c) => ({ key: c.key as string, name: c.name as string, accountId: str(c.accountId, '') }))
    : [];
  const tally = obj(r.tally);
  return {
    financialYearStartMonth: num(r.financialYearStartMonth, d.financialYearStartMonth),
    revenueAccountByTaxClass,
    expenseCategories: cats.length > 0 ? cats : d.expenseCategories.map((c) => ({ ...c })),
    cardFeeAccountKey: 'BANK_CHARGES',
    defaultPaymentTermsDays: num(r.defaultPaymentTermsDays, d.defaultPaymentTermsDays),
    lockRequiresPin: typeof r.lockRequiresPin === 'boolean' ? r.lockRequiresPin : d.lockRequiresPin,
    cashDifferenceTolerance: num(r.cashDifferenceTolerance, d.cashDifferenceTolerance),
    tally: {
      companyName: str(tally.companyName, d.tally.companyName),
      salesVoucherType: str(tally.salesVoucherType, d.tally.salesVoucherType) || d.tally.salesVoucherType,
      purchaseVoucherType: str(tally.purchaseVoucherType, d.tally.purchaseVoucherType) || d.tally.purchaseVoucherType,
    },
  };
}
