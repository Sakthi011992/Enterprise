import { AccountType } from '@prisma/client';

/**
 * Default Indian restaurant chart of accounts (docs/phase-7/PLAN.md 2.3). `systemKey` is the stable key the
 * posting engine uses; accounts may be renamed but never deleted or retyped. Groups (isGroup, no systemKey)
 * are keyed by code. `parentCode` points at a group (or, for 3010, at the equity account 3000).
 */
export interface ChartDef {
  code: string;
  name: string;
  type: AccountType;
  isGroup?: boolean;
  systemKey?: string;
  parentCode?: string;
}

const A: AccountType = 'ASSET';
const L: AccountType = 'LIABILITY';
const E: AccountType = 'EQUITY';
const I: AccountType = 'INCOME';
const X: AccountType = 'EXPENSE';

export const DEFAULT_CHART: readonly ChartDef[] = [
  { code: '1000', name: 'Current assets', type: A, isGroup: true },
  { code: '1010', name: 'Cash in drawer', type: A, systemKey: 'CASH', parentCode: '1000' },
  { code: '1020', name: 'Petty cash', type: A, systemKey: 'PETTY_CASH', parentCode: '1000' },
  { code: '1030', name: 'Bank', type: A, systemKey: 'BANK', parentCode: '1000' },
  { code: '1040', name: 'Card clearing', type: A, systemKey: 'CARD_CLEARING', parentCode: '1000' },
  { code: '1050', name: 'UPI clearing', type: A, systemKey: 'UPI_CLEARING', parentCode: '1000' },
  { code: '1060', name: 'House accounts receivable', type: A, systemKey: 'AR_HOUSE', parentCode: '1000' },
  { code: '1070', name: 'Franchise receivable', type: A, systemKey: 'FRANCHISE_RECEIVABLE', parentCode: '1000' },
  { code: '1080', name: 'Aggregator receivable', type: A, systemKey: 'AGGREGATOR_RECEIVABLE', parentCode: '1000' },
  { code: '1100', name: 'Inventory — liquor', type: A, systemKey: 'INVENTORY_LIQUOR', parentCode: '1000' },
  { code: '1110', name: 'Inventory — food & other', type: A, systemKey: 'INVENTORY_OTHER', parentCode: '1000' },
  { code: '1150', name: 'Inter-outlet clearing', type: A, systemKey: 'INTER_OUTLET_CLEARING', parentCode: '1000' },
  { code: '1200', name: 'GST input', type: A, isGroup: true, parentCode: '1000' },
  { code: '1201', name: 'GST input — CGST', type: A, systemKey: 'GST_INPUT_CGST', parentCode: '1200' },
  { code: '1202', name: 'GST input — SGST', type: A, systemKey: 'GST_INPUT_SGST', parentCode: '1200' },
  { code: '1203', name: 'GST input — IGST', type: A, systemKey: 'GST_INPUT_IGST', parentCode: '1200' },
  { code: '1210', name: 'TDS receivable', type: A, systemKey: 'TDS_RECEIVABLE', parentCode: '1000' },
  { code: '1300', name: 'Suspense', type: A, systemKey: 'SUSPENSE', parentCode: '1000' },

  { code: '2000', name: 'Current liabilities', type: L, isGroup: true },
  { code: '2010', name: 'Accounts payable', type: L, systemKey: 'AP', parentCode: '2000' },
  { code: '2020', name: 'GST output', type: L, isGroup: true, parentCode: '2000' },
  { code: '2021', name: 'GST output — CGST', type: L, systemKey: 'GST_OUTPUT_CGST', parentCode: '2020' },
  { code: '2022', name: 'GST output — SGST', type: L, systemKey: 'GST_OUTPUT_SGST', parentCode: '2020' },
  { code: '2023', name: 'GST output — IGST', type: L, systemKey: 'GST_OUTPUT_IGST', parentCode: '2020' },
  { code: '2030', name: 'Customer deposits', type: L, systemKey: 'CUSTOMER_DEPOSITS', parentCode: '2000' },
  { code: '2040', name: 'Tips payable', type: L, systemKey: 'TIPS_PAYABLE', parentCode: '2000' },
  { code: '2050', name: 'Service charge payable', type: L, systemKey: 'SERVICE_CHARGE', parentCode: '2000' },
  { code: '2060', name: 'Loyalty points liability', type: L, systemKey: 'LOYALTY_LIABILITY', parentCode: '2000' },
  { code: '2070', name: 'Payroll payable', type: L, systemKey: 'PAYROLL_PAYABLE', parentCode: '2000' },
  { code: '2080', name: 'Franchisor payable', type: L, systemKey: 'FRANCHISOR_PAYABLE', parentCode: '2000' },

  { code: '3000', name: "Owner's equity", type: E, systemKey: 'EQUITY' },
  { code: '3010', name: 'Opening balances', type: E, systemKey: 'OPENING', parentCode: '3000' },

  { code: '4000', name: 'Income', type: I, isGroup: true },
  { code: '4100', name: 'Food sales', type: I, systemKey: 'SALES_FOOD', parentCode: '4000' },
  { code: '4200', name: 'Liquor sales', type: I, systemKey: 'SALES_LIQUOR', parentCode: '4000' },
  { code: '4300', name: 'Beverage sales', type: I, systemKey: 'SALES_BEVERAGE', parentCode: '4000' },
  { code: '4900', name: 'Other sales', type: I, systemKey: 'SALES_OTHER', parentCode: '4000' },
  { code: '4910', name: 'Delivery & packaging charges', type: I, systemKey: 'DELIVERY_CHARGES', parentCode: '4000' },
  { code: '4950', name: 'Discounts given', type: I, systemKey: 'DISCOUNTS', parentCode: '4000' },
  { code: '4960', name: 'Round-off', type: I, systemKey: 'ROUND_OFF', parentCode: '4000' },
  { code: '4970', name: 'Service charge income', type: I, systemKey: 'SERVICE_CHARGE_INCOME', parentCode: '4000' },
  { code: '4980', name: 'Royalty income', type: I, systemKey: 'ROYALTY_INCOME', parentCode: '4000' },
  { code: '4985', name: 'Franchise marketing fee income', type: I, systemKey: 'MARKETING_FEE_INCOME', parentCode: '4000' },
  { code: '4990', name: 'Supply sales to franchisees', type: I, systemKey: 'SUPPLY_SALES', parentCode: '4000' },

  { code: '5000', name: 'Cost of goods sold — liquor', type: X, systemKey: 'COGS_LIQUOR' },
  { code: '5010', name: 'Cost of goods sold — food & other', type: X, systemKey: 'COGS_OTHER' },
  { code: '5100', name: 'Wastage', type: X, systemKey: 'WASTAGE' },
  { code: '5200', name: 'Purchase returns / debit notes', type: X, systemKey: 'PURCHASE_RETURNS' },

  { code: '6000', name: 'Operating expenses', type: X, isGroup: true },
  { code: '6010', name: 'Utilities', type: X, systemKey: 'EXP_UTILITIES', parentCode: '6000' },
  { code: '6020', name: 'Rent', type: X, systemKey: 'EXP_RENT', parentCode: '6000' },
  { code: '6030', name: 'Salaries & advances', type: X, systemKey: 'EXP_SALARIES_ADVANCE', parentCode: '6000' },
  { code: '6040', name: 'Repairs & maintenance', type: X, systemKey: 'EXP_REPAIRS', parentCode: '6000' },
  { code: '6050', name: 'Petty expenses', type: X, systemKey: 'EXP_PETTY_CASH', parentCode: '6000' },
  { code: '6060', name: 'Marketing', type: X, systemKey: 'EXP_MARKETING', parentCode: '6000' },
  { code: '6070', name: 'Licences & fees', type: X, systemKey: 'EXP_LICENCES', parentCode: '6000' },
  { code: '6080', name: 'Consumables', type: X, systemKey: 'EXP_CONSUMABLES', parentCode: '6000' },
  { code: '6090', name: 'Other expenses', type: X, systemKey: 'EXP_OTHER', parentCode: '6000' },
  { code: '6100', name: 'Bank charges & card fees', type: X, systemKey: 'BANK_CHARGES', parentCode: '6000' },
  { code: '6110', name: 'Cash short / over', type: X, systemKey: 'CASH_SHORT_OVER', parentCode: '6000' },
  { code: '6120', name: 'Loyalty redemptions', type: X, systemKey: 'LOYALTY_EXPENSE', parentCode: '6000' },
  { code: '6130', name: 'Royalty & franchise fees', type: X, systemKey: 'EXP_ROYALTY', parentCode: '6000' },
  { code: '6140', name: 'Aggregator commission', type: X, systemKey: 'EXP_AGGREGATOR_COMMISSION', parentCode: '6000' },
  { code: '6150', name: 'Aggregator other deductions', type: X, systemKey: 'EXP_AGGREGATOR_OTHER', parentCode: '6000' },
];

/** Every systemKey in the default chart (A-B / A-C / A-D post to these). */
export const SYSTEM_KEYS: readonly string[] = DEFAULT_CHART.flatMap((d) => (d.systemKey ? [d.systemKey] : []));
