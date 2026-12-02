import { Inject, Injectable, Optional } from '@nestjs/common';
import { Expense, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { AccountingConfigService } from '../../accounting-config/accounting-config.service';
import { AccountingSetupService } from '../../accounting-config/accounting-setup.service';
import { sniffStockFile, MAX_STOCK_UPLOAD_BYTES } from '../../inventory/stock-uploads.service';
import { PermissionsService } from '../../personas/permissions.service';
import { STORAGE_SERVICE, StorageService } from '../../uploads/storage.interface';
import { AccountingHooks } from '../accounting-hooks';
import { isoDate, money, splitGstAmount } from '../accounting-math';
import { LedgerService } from '../ledger.service';
import { CreateExpenseDto, ExpensePaidFrom, ExpenseQueryDto, UpdateExpenseDto } from './dto/expenses.dto';
import { ExpensesRepository } from './expenses.repository';

/** Expense paidFrom to the ledger account key it credits. */
export const PAID_FROM_ACCOUNT: Record<ExpensePaidFrom, string> = { CASH_DRAWER: 'CASH', PETTY_CASH: 'PETTY_CASH', BANK: 'BANK' };

export interface ExpenseView {
  id: string;
  outletId: string;
  date: string;
  category: string;
  categoryName: string;
  paidTo: string;
  amount: string;
  gstAmount: string;
  paidFrom: string;
  reference: string | null;
  receiptUrl: string | null;
  /** The board's "Missing" flag. */
  receiptMissing: boolean;
  notes: string | null;
  createdById: string | null;
  createdAt: string;
}

/**
 * Expenses (PLAN 2.6). Journal (source EXPENSE): Dr the category account (net of GST) + Dr GST input (CGST/SGST
 * halves) / Cr CASH | PETTY_CASH | BANK. Edit = `reverseBySource` + post under the same sourceId (the ledger retires
 * the reversed pair); delete = soft delete + reverse. A locked day refuses create, edit and delete
 * (`DAY_LOCKED`, for the old and the new date). A cashier (accounting.expenses LIMITED) may only record, change or
 * delete their own expense paid from the cash drawer, dated today.
 */
@Injectable()
export class ExpensesService {
  constructor(
    private repo: ExpensesRepository,
    private ledger: LedgerService,
    private config: AccountingConfigService,
    private setup: AccountingSetupService,
    private permissions: PermissionsService,
    @Inject(STORAGE_SERVICE) private storage: StorageService,
    @Optional() private hooks?: AccountingHooks,
  ) {}

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /accounting/expenses: rows plus totals per category. A cashier sees only their own drawer expenses of today. */
  async list(q: ExpenseQueryDto, auth: AuthUser) {
    const today = await this.today(auth.outletId);
    const limited = this.isLimited(auth);
    const cfg = await this.config.get(auth.tenantId);
    const rows = await this.repo.list({
      outletId: limited ? auth.outletId : q.outletId ?? auth.outletId,
      from: limited ? toDateOnly(today) : q.from ? toDateOnly(q.from) : undefined,
      to: limited ? toDateOnly(today) : q.to ? toDateOnly(q.to) : undefined,
      category: q.category,
      createdById: limited ? auth.userId : undefined,
    });
    const names = new Map(cfg.expenseCategories.map((c) => [c.key, c.name]));
    const totals = new Map<string, { category: string; name: string; amount: Prisma.Decimal; count: number }>();
    for (const r of rows) {
      const t = totals.get(r.category) ?? { category: r.category, name: names.get(r.category) ?? r.category, amount: new Prisma.Decimal(0), count: 0 };
      t.amount = t.amount.plus(r.amount);
      t.count += 1;
      totals.set(r.category, t);
    }
    return {
      data: rows.map((r) => this.view(r, names)),
      totalsByCategory: [...totals.values()]
        .sort((a, b) => b.amount.comparedTo(a.amount))
        .map((t) => ({ category: t.category, name: t.name, amount: t.amount.toFixed(2), count: t.count })),
    };
  }

  // ===========================================================================
  // Writes
  // ===========================================================================

  async create(dto: CreateExpenseDto, auth: AuthUser): Promise<ExpenseView> {
    await this.setup.ensureChart(auth.tenantId);
    const cfg = await this.config.get(auth.tenantId);
    const category = cfg.expenseCategories.find((c) => c.key === dto.category);
    if (!category) throw apiError(400, 'CATEGORY_INVALID', 'Unknown expense category', { field: 'category' });
    const today = await this.today(auth.outletId);
    const date = dto.date ?? today;
    if (date > today) throw apiError(400, 'DATE_IN_FUTURE', 'An expense cannot be dated in the future', { field: 'date' });
    const amount = money(dto.amount);
    const gst = money(dto.gstAmount ?? 0);
    this.assertGst(amount, gst);
    if (this.isLimited(auth)) this.assertLimited({ date, paidFrom: dto.paidFrom, createdById: auth.userId }, today, auth);
    await this.hooks?.assertOpen(auth.outletId, toDateOnly(date));

    const row = await this.repo.transaction(async (tx) => {
      const created = await this.repo.create(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date: toDateOnly(date),
        category: category.key,
        paidTo: dto.paidTo.trim(),
        amount,
        gstAmount: gst,
        paidFrom: dto.paidFrom,
        reference: dto.reference?.trim() || null,
        receiptUrl: dto.receiptUrl?.trim() || null,
        notes: dto.notes?.trim() || null,
        createdById: auth.userId,
      });
      await this.post(tx, created, category, created.id, auth.tenantId, auth.userId);
      return created;
    });
    return this.view(row, new Map(cfg.expenseCategories.map((c) => [c.key, c.name])));
  }

  async update(id: string, dto: UpdateExpenseDto, auth: AuthUser): Promise<ExpenseView> {
    await this.setup.ensureChart(auth.tenantId);
    const cfg = await this.config.get(auth.tenantId);
    const today = await this.today(auth.outletId);
    const limited = this.isLimited(auth);

    const row = await this.repo.transaction(async (tx) => {
      await this.repo.lock(tx, id);
      const old = await this.repo.findById(id, tx);
      if (!old) throw apiError(404, 'EXPENSE_NOT_FOUND', 'Expense not found');
      if (limited) this.assertLimited({ date: isoDate(old.date), paidFrom: old.paidFrom, createdById: old.createdById }, today, auth);

      const categoryKey = dto.category ?? old.category;
      const category = cfg.expenseCategories.find((c) => c.key === categoryKey);
      if (!category) throw apiError(400, 'CATEGORY_INVALID', 'Unknown expense category', { field: 'category' });
      const date = dto.date ?? isoDate(old.date);
      if (date > today) throw apiError(400, 'DATE_IN_FUTURE', 'An expense cannot be dated in the future', { field: 'date' });
      const paidFrom = (dto.paidFrom ?? old.paidFrom) as ExpensePaidFrom;
      const amount = dto.amount !== undefined ? money(dto.amount) : old.amount;
      const gst = dto.gstAmount !== undefined ? money(dto.gstAmount) : old.gstAmount;
      this.assertGst(amount, gst);
      if (limited) this.assertLimited({ date, paidFrom, createdById: old.createdById }, today, auth);

      // A locked day is immutable: the old date, and the new one if it moves.
      await this.hooks?.assertOpen(old.outletId, old.date);
      if (date !== isoDate(old.date)) await this.hooks?.assertOpen(old.outletId, toDateOnly(date));

      // Decide before saving: the update may hand back (or mutate) the same row object.
      const financial =
        categoryKey !== old.category || !amount.eq(old.amount) || !gst.eq(old.gstAmount) || paidFrom !== old.paidFrom || date !== isoDate(old.date);

      const blank = (v: string | undefined) => (v === undefined ? undefined : v.trim() || null);
      const next = await this.repo.update(tx, id, {
        date: toDateOnly(date),
        category: category.key,
        paidTo: dto.paidTo !== undefined ? dto.paidTo.trim() : undefined,
        amount,
        gstAmount: gst,
        paidFrom,
        reference: blank(dto.reference),
        receiptUrl: blank(dto.receiptUrl),
        notes: blank(dto.notes),
      });

      if (financial) {
        // Reverse the live journal (retires its sourceId), then post again under the same (EXPENSE, id).
        await this.ledger.reverseBySource(tx, auth.tenantId, 'EXPENSE', id, `Expense ${id} edited`, { createdById: auth.userId });
        await this.post(tx, next, category, id, auth.tenantId, auth.userId);
      }
      return next;
    });
    return this.view(row, new Map(cfg.expenseCategories.map((c) => [c.key, c.name])));
  }

  /** DELETE /accounting/expenses/:id: soft delete and reverse the live journal. */
  async remove(id: string, auth: AuthUser): Promise<{ success: true }> {
    const today = await this.today(auth.outletId);
    const limited = this.isLimited(auth);
    await this.repo.transaction(async (tx) => {
      await this.repo.lock(tx, id);
      const old = await this.repo.findById(id, tx);
      if (!old) throw apiError(404, 'EXPENSE_NOT_FOUND', 'Expense not found');
      if (limited) this.assertLimited({ date: isoDate(old.date), paidFrom: old.paidFrom, createdById: old.createdById }, today, auth);
      await this.hooks?.assertOpen(old.outletId, old.date);
      await this.repo.update(tx, id, { deletedAt: new Date() });
      await this.ledger.reverseBySource(tx, auth.tenantId, 'EXPENSE', id, `Expense ${id} deleted`, { createdById: auth.userId });
    });
    return { success: true };
  }

  /** POST /accounting/expenses/receipt: stores a receipt photo or PDF and returns its URL for `receiptUrl`. */
  async uploadReceipt(file: Express.Multer.File | undefined): Promise<{ url: string }> {
    if (!file || !file.buffer || file.buffer.length === 0) throw apiError(400, 'INVALID_FILE', 'A file is required');
    if (file.buffer.length > MAX_STOCK_UPLOAD_BYTES) throw apiError(400, 'INVALID_FILE', 'The file is larger than 8 MB');
    if (!sniffStockFile(file.buffer)) throw apiError(400, 'INVALID_FILE', 'Upload a jpg, png or pdf file');
    return { url: await this.storage.save(file.buffer, file.originalname, 'receipts') };
  }

  // ===========================================================================

  /** Dr category (net) + GST input / Cr the paid-from account. */
  private post(tx: Prisma.TransactionClient, e: Expense, category: { accountId: string; name: string }, sourceId: string, tenantId: string, userId: string) {
    const net = e.amount.minus(e.gstAmount);
    const g = splitGstAmount(e.gstAmount, false);
    const lines: { accountKey?: string; accountId?: string; debit?: Prisma.Decimal; credit?: Prisma.Decimal; memo?: string }[] = [
      category.accountId ? { accountId: category.accountId, debit: net, memo: e.paidTo } : { accountKey: 'EXP_OTHER', debit: net, memo: e.paidTo },
    ];
    if (g.cgst.gt(0)) lines.push({ accountKey: 'GST_INPUT_CGST', debit: g.cgst });
    if (g.sgst.gt(0)) lines.push({ accountKey: 'GST_INPUT_SGST', debit: g.sgst });
    lines.push({ accountKey: PAID_FROM_ACCOUNT[e.paidFrom as ExpensePaidFrom], credit: e.amount });
    return this.ledger.post(tx, {
      tenantId,
      outletId: e.outletId,
      date: e.date,
      source: 'EXPENSE',
      sourceId,
      narration: `Expense · ${e.paidTo} · ${category.name}`,
      createdById: userId,
      lines,
    });
  }

  private assertGst(amount: Prisma.Decimal, gst: Prisma.Decimal) {
    if (gst.gte(amount)) throw apiError(400, 'GST_EXCEEDS_AMOUNT', 'GST must be less than the expense amount', { field: 'gstAmount' });
  }

  private isLimited(auth: AuthUser): boolean {
    return !this.permissions.check(auth, 'accounting.expenses', 'APPROVE');
  }

  /** LIMITED scope: paid from the cash drawer, dated today, and the caller's own. */
  private assertLimited(e: { date: string; paidFrom: string; createdById: string | null }, today: string, auth: AuthUser) {
    if (e.paidFrom !== 'CASH_DRAWER' || e.date !== today || e.createdById !== auth.userId) {
      throw apiError(403, 'PERMISSION_DENIED', 'You can only record expenses paid from the cash drawer, dated today', {
        permission: 'accounting.expenses',
        required: 'EDIT',
      });
    }
  }

  private view(r: Expense, names: Map<string, string>): ExpenseView {
    return {
      id: r.id,
      outletId: r.outletId,
      date: isoDate(r.date),
      category: r.category,
      categoryName: names.get(r.category) ?? r.category,
      paidTo: r.paidTo,
      amount: r.amount.toFixed(2),
      gstAmount: r.gstAmount.toFixed(2),
      paidFrom: r.paidFrom,
      reference: r.reference,
      receiptUrl: r.receiptUrl,
      receiptMissing: !r.receiptUrl,
      notes: r.notes,
      createdById: r.createdById,
      createdAt: r.createdAt.toISOString(),
    };
  }

  private async today(outletId: string): Promise<string> {
    return businessDateFor(new Date(), await this.repo.outletTimezone(outletId), '05:00');
  }
}
