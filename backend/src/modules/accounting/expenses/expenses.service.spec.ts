import { auth, cashierAuth, codeOf, D, dateOnly, FAKE_TIMER_OPTIONS, FakeLedger, fakePermissions, lockHooks } from '../payables/accounting-test-kit';
import { ExpensesService } from './expenses.service';

class FakeRepo {
  rows: any[] = [];
  locks: string[] = [];
  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn({});
  constructor(private ledger: FakeLedger) {}
  outletTimezone = async () => 'Asia/Kolkata';
  list = async (w: any) =>
    this.rows.filter(
      (r) =>
        r.outletId === w.outletId &&
        !r.deletedAt &&
        (!w.from || r.date >= w.from) &&
        (!w.to || r.date <= w.to) &&
        (!w.category || r.category === w.category) &&
        (!w.createdById || r.createdById === w.createdById),
    );
  lock = async (_tx: unknown, id: string) => void this.locks.push(id);
  findById = async (id: string) => this.rows.find((r) => r.id === id && !r.deletedAt) ?? null;
  create = async (_tx: unknown, data: any) => {
    const row = { id: `e${this.rows.length + 1}`, createdAt: new Date('2026-12-01T05:00:00Z'), updatedAt: new Date(), deletedAt: null, ...data };
    this.rows.push(row);
    return row;
  };
  update = async (_tx: unknown, id: string, data: any) => {
    const r = this.rows.find((x) => x.id === id);
    for (const [k, v] of Object.entries(data)) if (v !== undefined) r[k] = v;
    return r;
  };
}

const categories = [
  { key: 'petty_cash', name: 'Petty cash', accountId: 'acc:EXP_PETTY_CASH' },
  { key: 'utilities', name: 'Utilities', accountId: 'acc:EXP_UTILITIES' },
  { key: 'repairs', name: 'Repairs & maintenance', accountId: 'acc:EXP_REPAIRS' },
];
const config: any = { get: async () => ({ expenseCategories: categories }) };
const setup: any = { ensureChart: async () => undefined };

function build() {
  const ledger = new FakeLedger();
  const repo = new FakeRepo(ledger);
  const saved: { buffer: Buffer; name: string; folder: string }[] = [];
  const storage: any = { save: async (buffer: Buffer, name: string, folder: string) => (saved.push({ buffer, name, folder }), `/uploads/${folder}/${name}`), remove: async () => undefined };
  const svc = new ExpensesService(repo as any, ledger as any, config, setup, fakePermissions, storage, lockHooks(ledger));
  return { svc, repo, ledger, saved };
}

const shape = (e: any) => e.lines.map((l: any) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)]);
const ice = { category: 'petty_cash', paidTo: 'Ice supplier', amount: 1800, paidFrom: 'CASH_DRAWER' as const, receiptUrl: '/uploads/receipts/ice.jpg' };

describe('ExpensesService', () => {
  beforeAll(() => jest.useFakeTimers(FAKE_TIMER_OPTIONS as any));
  afterAll(() => jest.useRealTimers());

  describe('create (exit test step 4)', () => {
    it('Ice supplier 1,800 from the cash drawer posts Dr category / Cr CASH, dated today, with the receipt', async () => {
      const { svc, ledger } = build();
      const v = await svc.create(ice, auth);
      expect(v).toMatchObject({ date: '2026-12-01', category: 'petty_cash', categoryName: 'Petty cash', amount: '1800.00', gstAmount: '0.00', paidFrom: 'CASH_DRAWER', receiptMissing: false });
      expect(ledger.entries[0]).toMatchObject({ source: 'EXPENSE', sourceId: 'e1', outletId: 'o1' });
      expect(shape(ledger.entries[0])).toEqual([['acc:EXP_PETTY_CASH', '1800.00', '0.00'], ['acc:CASH', '0.00', '1800.00']]);
    });

    it('Electricity 62,400 from the bank without a receipt is flagged Missing and credits BANK', async () => {
      const { svc, ledger } = build();
      const v = await svc.create({ category: 'utilities', paidTo: 'Electricity board', amount: 62400, paidFrom: 'BANK', date: '2026-11-18' }, auth);
      expect(v.receiptMissing).toBe(true);
      expect(v.date).toBe('2026-11-18');
      expect(shape(ledger.entries[0])).toEqual([['acc:EXP_UTILITIES', '62400.00', '0.00'], ['acc:BANK', '0.00', '62400.00']]);
    });

    it('splits the included GST into GST input CGST / SGST and debits the net to the category', async () => {
      const { svc, ledger } = build();
      await svc.create({ category: 'repairs', paidTo: 'Cooler repair', amount: 1180, gstAmount: 180, paidFrom: 'PETTY_CASH' }, auth);
      expect(shape(ledger.entries[0])).toEqual([
        ['acc:EXP_REPAIRS', '1000.00', '0.00'],
        ['acc:GST_INPUT_CGST', '90.00', '0.00'],
        ['acc:GST_INPUT_SGST', '90.00', '0.00'],
        ['acc:PETTY_CASH', '0.00', '1180.00'],
      ]);
    });

    it('validates the category, the date, the GST and the lock', async () => {
      const { svc, repo, ledger } = build();
      expect((await codeOf(svc.create({ ...ice, category: 'nope' }, auth))).code).toBe('CATEGORY_INVALID');
      expect((await codeOf(svc.create({ ...ice, date: '2026-12-02' }, auth))).code).toBe('DATE_IN_FUTURE');
      expect((await codeOf(svc.create({ ...ice, gstAmount: 1800 }, auth))).code).toBe('GST_EXCEEDS_AMOUNT');
      ledger.lockedDates.add('2026-12-01');
      expect((await codeOf(svc.create(ice, auth))).code).toBe('DAY_LOCKED');
      expect(repo.rows).toHaveLength(0);
    });
  });

  describe('edit and delete', () => {
    it('an amount change reverses the live journal and posts again under the same sourceId; the books show only the new amount', async () => {
      const { svc, ledger, repo } = build();
      const v = await svc.create(ice, auth);
      const edited = await svc.update(v.id, { amount: 2000 }, auth);
      expect(edited.amount).toBe('2000.00');
      expect(ledger.entries.map((e) => [e.sourceId, e.reversalOfId])).toEqual([['e1~reversed~je1', null], ['e1#rev', 'je1'], ['e1', null]]);
      expect(ledger.balance('CASH').toFixed(2)).toBe('-2000.00');
      expect(ledger.balance('EXP_PETTY_CASH').toFixed(2)).toBe('2000.00');
      await svc.update(v.id, { paidFrom: 'BANK' }, auth);
      expect(ledger.live('EXPENSE')).toHaveLength(1);
      expect(ledger.live('EXPENSE')[0].sourceId).toBe('e1');
      expect(ledger.balance('CASH').toFixed(2)).toBe('0.00');
      expect(ledger.balance('BANK').toFixed(2)).toBe('-2000.00');
      expect(repo.locks).toEqual(['e1', 'e1']);
    });

    it('does not re-post for a receipt, notes, reference or payee change (and an empty string clears)', async () => {
      const { svc, ledger } = build();
      const v = await svc.create(ice, auth);
      const e = await svc.update(v.id, { receiptUrl: '', notes: 'checked', paidTo: 'Ice Co' }, auth);
      expect(e).toMatchObject({ receiptMissing: true, notes: 'checked', paidTo: 'Ice Co' });
      expect(ledger.entries).toHaveLength(1);
    });

    it('is refused with DAY_LOCKED once the expense date is locked (exit test step 7), for edit and delete', async () => {
      const { svc, ledger, repo } = build();
      const v = await svc.create({ category: 'utilities', paidTo: 'Electricity board', amount: 500, paidFrom: 'BANK', date: '2026-11-20' }, auth);
      ledger.lockedDates.add('2026-11-20');
      const edit = await codeOf(svc.update(v.id, { amount: 900 }, auth));
      expect(edit).toMatchObject({ status: 409, code: 'DAY_LOCKED' });
      expect((await codeOf(svc.update(v.id, { notes: 'x' }, auth))).code).toBe('DAY_LOCKED'); // any edit of a locked day
      expect((await codeOf(svc.remove(v.id, auth))).code).toBe('DAY_LOCKED');
      expect(repo.rows[0].amount.toFixed(2)).toBe('500.00');
      expect(repo.rows[0].deletedAt).toBeNull();
      expect(ledger.entries).toHaveLength(1);
    });

    it('moving an expense into a locked day is refused too', async () => {
      const { svc, ledger } = build();
      const v = await svc.create(ice, auth);
      ledger.lockedDates.add('2026-11-30');
      expect((await codeOf(svc.update(v.id, { date: '2026-11-30' }, auth))).code).toBe('DAY_LOCKED');
    });

    it('delete soft-deletes, reverses the journal and hides the row; a second delete is a 404', async () => {
      const { svc, ledger, repo } = build();
      const v = await svc.create(ice, auth);
      await svc.remove(v.id, auth);
      expect(repo.rows[0].deletedAt).toBeInstanceOf(Date);
      expect(ledger.live('EXPENSE')).toHaveLength(0);
      expect(ledger.balance('CASH').toFixed(2)).toBe('0.00');
      expect((await svc.list({}, auth)).data).toHaveLength(0);
      expect((await codeOf(svc.remove(v.id, auth))).status).toBe(404);
    });

    it('editing a seeded expense that never had a journal posts it under the bare id', async () => {
      const { svc, ledger, repo } = build();
      repo.rows.push({
        id: 'seed1', tenantId: 't1', outletId: 'o1', date: dateOnly('2026-11-18'), category: 'utilities', paidTo: 'Electricity board',
        amount: D(62400), gstAmount: D(0), paidFrom: 'BANK', reference: null, receiptUrl: null, notes: null, createdById: 'u1', createdAt: new Date(), deletedAt: null,
      });
      await svc.update('seed1', { amount: 62500 }, auth);
      expect(ledger.entries).toHaveLength(1);
      expect(ledger.entries[0].sourceId).toBe('seed1');
    });
  });

  describe('LIMITED (cashier)', () => {
    it('may record their own drawer expense dated today, edit it, and delete it', async () => {
      const { svc } = build();
      const v = await svc.create(ice, cashierAuth);
      expect(v.createdById).toBe('u2');
      await svc.update(v.id, { amount: 1900 }, cashierAuth);
      await svc.remove(v.id, cashierAuth);
    });

    it('is refused for a bank / petty-cash expense, a past date, and anybody else\'s expense', async () => {
      const { svc } = build();
      for (const over of [{ paidFrom: 'BANK' as const }, { paidFrom: 'PETTY_CASH' as const }, { date: '2026-11-30' }]) {
        expect(await codeOf(svc.create({ ...ice, ...over }, cashierAuth))).toMatchObject({ status: 403, code: 'PERMISSION_DENIED' });
      }
      const others = await svc.create(ice, auth); // the accountant's
      expect((await codeOf(svc.update(others.id, { amount: 1 + 1 }, cashierAuth))).code).toBe('PERMISSION_DENIED');
      expect((await codeOf(svc.remove(others.id, cashierAuth))).code).toBe('PERMISSION_DENIED');
      const mine = await svc.create(ice, cashierAuth);
      expect((await codeOf(svc.update(mine.id, { paidFrom: 'BANK' }, cashierAuth))).code).toBe('PERMISSION_DENIED');
      expect((await codeOf(svc.update(mine.id, { date: '2026-11-30' }, cashierAuth))).code).toBe('PERMISSION_DENIED');
    });

    it('sees only their own expenses of today in the list', async () => {
      const { svc } = build();
      await svc.create(ice, cashierAuth);
      await svc.create({ ...ice, paidTo: 'Someone else' }, auth);
      await svc.create({ ...ice, paidTo: 'Yesterday', date: '2026-11-30' }, auth);
      const res = await svc.list({ from: '2026-01-01' }, cashierAuth);
      expect(res.data.map((e) => e.paidTo)).toEqual(['Ice supplier']);
    });
  });

  describe('list', () => {
    it('filters by dates and category and totals per category, biggest first', async () => {
      const { svc } = build();
      await svc.create(ice, auth);
      await svc.create({ ...ice, amount: 200, paidTo: 'Ice again' }, auth);
      await svc.create({ category: 'utilities', paidTo: 'Electricity board', amount: 62400, paidFrom: 'BANK', date: '2026-11-18' }, auth);
      const all = await svc.list({}, auth);
      expect(all.totalsByCategory).toEqual([
        { category: 'utilities', name: 'Utilities', amount: '62400.00', count: 1 },
        { category: 'petty_cash', name: 'Petty cash', amount: '2000.00', count: 2 },
      ]);
      expect((await svc.list({ from: '2026-12-01', to: '2026-12-01' }, auth)).data).toHaveLength(2);
      expect((await svc.list({ category: 'utilities' }, auth)).data.map((e) => e.paidTo)).toEqual(['Electricity board']);
      expect((await svc.list({ outletId: 'other' }, auth)).data).toHaveLength(0);
    });
  });

  describe('uploadReceipt', () => {
    it('stores a jpg under receipts and rejects text, empty and oversize files', async () => {
      const { svc, saved } = build();
      const jpg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
      expect(await svc.uploadReceipt({ buffer: jpg, originalname: 'ice.jpg' } as any)).toEqual({ url: '/uploads/receipts/ice.jpg' });
      expect(saved[0].folder).toBe('receipts');
      expect((await codeOf(svc.uploadReceipt({ buffer: Buffer.from('hello'), originalname: 'a.txt' } as any))).code).toBe('INVALID_FILE');
      expect((await codeOf(svc.uploadReceipt(undefined))).code).toBe('INVALID_FILE');
      expect((await codeOf(svc.uploadReceipt({ buffer: Buffer.alloc(8 * 1024 * 1024 + 1, 0xff), originalname: 'big.jpg' } as any))).code).toBe('INVALID_FILE');
    });
  });
});
