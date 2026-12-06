import { Prisma } from '@prisma/client';
import { FakeAccountingRepo, setupMock, TENANT } from '../accounting/accounting-test-kit';
import { LedgerService } from '../accounting/ledger.service';
import { FranchiseService } from './franchise.service';

export { TENANT };
export const MAIN = 'main-outlet';
export const POL = 'pol-outlet';
export const ROOF = 'roof-outlet';

const D = (v: Prisma.Decimal | number | string | null | undefined) => new Prisma.Decimal(v ?? 0);

/** Pollachi: franchise outlet with the exit-test agreement (royalty 6 %, marketing 2 %, from 1 Nov 2026). */
export const POLLACHI = {
  id: POL,
  name: 'Pollachi',
  code: 'POL',
  ownership: 'FRANCHISE',
  timezone: 'Asia/Kolkata',
  legalName: 'Green Valley Hospitality LLP',
  gstin: '33AAAAA0000A1Z5',
  stateCode: '33',
  address: null,
  franchise: {
    id: 'ag1',
    outletId: POL,
    franchiseeName: 'Green Valley Hospitality LLP',
    startDate: new Date('2026-11-01T00:00:00Z'),
    royaltyPercent: D(6),
    marketingFeePercent: D(2),
    supplyMarkupPercent: D(10),
    active: true,
  },
};

export const MAIN_OUTLET = {
  id: MAIN, name: 'Main outlet', code: 'MAIN', ownership: 'COMPANY_OWNED', timezone: 'Asia/Kolkata',
  legalName: null, gstin: null, stateCode: '33', address: null, franchise: null,
};

/** In-memory FranchiseRepository: statements, receipts, closes and supply indents of one tenant. */
export class FakeFranchiseRepo {
  // Fresh copies per repo: a test that edits an outlet (e.g. the agreement start) must not leak into the next one.
  outlets: any[] = [
    { ...MAIN_OUTLET },
    { ...POLLACHI, franchise: { ...POLLACHI.franchise } },
  ];
  closes: { outletId: string; businessDate: Date; totals: unknown; lockedAt: Date | null }[] = [];
  indents: any[] = [];
  statements: any[] = [];
  receipts: any[] = [];
  seq = 0;

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  outlet = async (id: string) => this.outlets.find((o) => o.id === id) ?? null;
  franchiseOutlets = async (ids?: string[]) => this.outlets.filter((o) => o.ownership === 'FRANCHISE' && (!ids || ids.includes(o.id)));
  tenantName = async () => 'Pubstack Hospitality';
  outletTimezone = async () => 'Asia/Kolkata';
  lockedCloses = async (outletId: string, from: Date, to: Date) =>
    this.closes.filter((c) => c.outletId === outletId && c.lockedAt && c.businessDate >= from && c.businessDate <= to);

  supplyIndents = async (outletId: string) => this.indents.filter((i) => i.toOutletId === outletId && i.supplyInvoiceNo);
  findIndent = async (id: string) => this.indents.find((i) => i.id === id) ?? null;
  paidForIndent = async (indentId: string) => this.receipts.filter((r) => r.indentId === indentId).reduce((a, r) => a.plus(r.amount), D(0));
  paidByIndent = async (outletId: string) => {
    const m = new Map<string, Prisma.Decimal>();
    for (const r of this.receipts.filter((x) => x.outletId === outletId && x.indentId)) m.set(r.indentId, (m.get(r.indentId) ?? D(0)).plus(r.amount));
    return m;
  };

  findLiveStatement = async (outletId: string, month: string) => this.statements.find((s) => s.outletId === outletId && s.month === month) ?? null;
  countVoided = async (outletId: string, month: string) => this.statements.filter((s) => s.outletId === outletId && s.month.startsWith(`${month}#void-`)).length;
  createStatement = async (_tx: unknown, data: any) => {
    const row = { id: `st-${++this.seq}`, amountPaid: D(0), issuedAt: null, issuedById: null, createdAt: new Date(), updatedAt: new Date(), ...data };
    this.statements.push(row);
    return row;
  };
  findStatement = async (id: string) => {
    const s = this.statements.find((x) => x.id === id);
    return s ? { ...s, receipts: this.receipts.filter((r) => r.statementId === id) } : null;
  };
  updateStatement = async (_tx: unknown, id: string, data: any) => Object.assign(this.statements.find((x) => x.id === id), data);
  addPaid = async (_tx: unknown, id: string, amount: Prisma.Decimal) => {
    const s = this.statements.find((x) => x.id === id);
    s.amountPaid = s.amountPaid.plus(amount);
    return s;
  };
  listStatements = async (outletIds: string[], status?: string) =>
    this.statements.filter((s) => outletIds.includes(s.outletId) && (!status || s.status === status));
  billedStatements = async (outletId: string) => this.statements.filter((s) => s.outletId === outletId && ['ISSUED', 'PAID'].includes(s.status));
  createReceipt = async (_tx: unknown, data: any) => {
    const row = { id: `rc-${++this.seq}-aaaa`, createdAt: new Date(), ...data };
    this.receipts.push(row);
    return row;
  };
  receiptsOf = async (outletId: string, statementId?: string) => this.receipts.filter((r) => r.outletId === outletId && (!statementId || r.statementId === statementId));
  receiptCount = async (statementId: string) => this.receipts.filter((r) => r.statementId === statementId).length;

  /** Locks every date of Nov 2026 with net sales summing to 12,40,000 (the exit-test number). */
  lockNovember(outletId = POL, except: string[] = []) {
    for (let day = 1; day <= 30; day++) {
      const date = `2026-11-${String(day).padStart(2, '0')}`;
      if (except.includes(date)) continue;
      // Day 1: 52,000 - 1,000 = 51,000; the other 29 days: 42,000 - 1,000 = 41,000. Total 12,40,000.
      const gross = day === 1 ? '52000.00' : '42000.00';
      this.closes.push({ outletId, businessDate: new Date(`${date}T00:00:00Z`), totals: { gross, discounts: '1000.00' }, lockedAt: new Date('2026-12-01T00:00:00Z') });
    }
  }
}

export function build(scopeIds: string[] = [MAIN, POL, ROOF]) {
  const acct = new FakeAccountingRepo();
  const ledger = new LedgerService(acct as any, setupMock);
  const repo = new FakeFranchiseRepo();
  let counter = 0;
  const config = { get: async () => ({ franchisorStateCode: '33', royaltyGstPercent: '18.00', defaultSupplyGstPercent: '5.00', allowLiquorInterOutlet: false }) };
  const docs = { next: async () => ++counter };
  const audit = { record: jest.fn(async () => undefined) };
  const scope = { hoScope: async () => scopeIds };
  const pdf = { render: jest.fn(async () => ({ buffer: Buffer.from('pdf'), contentType: 'application/pdf' })) };
  const svc = new FranchiseService(repo as any, ledger, config as any, docs as any, audit as any, scope as any, pdf as any);
  return { svc, repo, acct, ledger, audit, pdf };
}

export const companyAuth = { userId: 'u1', tenantId: TENANT, outletId: MAIN, permissions: {} } as any;
export const franchiseAuth = { userId: 'gopal', tenantId: TENANT, outletId: POL, permissions: {} } as any;
