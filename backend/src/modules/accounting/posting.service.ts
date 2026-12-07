import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { AccountingConfigService } from '../accounting-config/accounting-config.service';
import { addDays, dayWindow } from '../orders/business-day-window';
import { isChargeItem } from '../orders/external-order'; // Phase 10 N-D
import { isoDate, money } from './accounting-math';
import { AccountingHooks, AccountingHookHandlers, DayCloseWarning, DayLockPosting } from './accounting-hooks';
import { AccountingRepository, Tx } from './accounting.repository';
import { dayLockedError, LedgerService, toLedgerDate } from './ledger.service';
import {
  billLines,
  billStatus,
  cogsLines,
  DayCloseFacts,
  dayCloseLinesFrom,
  debitNoteLines,
  inventorySplit,
  isInterState,
  movementValues,
  PostLine,
  Target,
  wastageLines,
} from './posting-rules';

const D = (v: Prisma.Decimal | number | string | null | undefined) => new Prisma.Decimal(v ?? 0);

/** Minimal DayClose shape the day-close builder reads (the Prisma row satisfies it). */
export interface DayCloseRow {
  id: string;
  tenantId: string;
  outletId: string;
  kind: string;
  businessDate: Date;
  totals: Prisma.JsonValue;
  cashCounted: Prisma.Decimal | null;
  cashExpected: Prisma.Decimal | null;
  createdById: string;
  lockedById: string | null;
}

/**
 * Binds the accounting hooks and implements the posting rules that need data (GRN -> bill, debit note, day close,
 * COGS, wastage). The pure line building lives in posting-rules.ts. Everything here runs in the caller's transaction.
 */
@Injectable()
export class AccountingPostingService implements OnModuleInit, AccountingHookHandlers {
  private readonly logger = new Logger(AccountingPostingService.name);

  constructor(
    private repo: AccountingRepository,
    private ledger: LedgerService,
    private config: AccountingConfigService,
    private hooks: AccountingHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bind(this);
  }

  // ---------------------------------------------------------------------------
  // Day lock
  // ---------------------------------------------------------------------------

  async assertOpen(outletId: string, businessDate: Date | string): Promise<void> {
    const d = toLedgerDate(businessDate);
    if (await this.repo.isDayLocked(outletId, d)) throw dayLockedError(d);
  }

  async assertOpenAt(outletId: string, at: Date): Promise<void> {
    const tz = await this.repo.outletTimezone(outletId);
    await this.assertOpen(outletId, businessDateFor(at, tz, '05:00'));
  }

  /** Journal date for something that happens "now" or on a past document date: the preferred date, or today when that day is locked. */
  private async openDate(tx: Tx, tenantId: string, outletId: string, preferred: Date): Promise<Date> {
    if (!(await this.repo.isDayLocked(outletId, preferred, tx))) return preferred;
    const tz = await this.repo.outletTimezone(outletId, tx);
    const today = toDateOnly(businessDateFor(new Date(), tz, '05:00'));
    this.logger.warn(`${isoDate(preferred)} is locked for outlet ${outletId}; posting on ${isoDate(today)} (tenant ${tenantId})`);
    return today;
  }

  // ---------------------------------------------------------------------------
  // GRN -> vendor bill (BILL)
  // ---------------------------------------------------------------------------

  /**
   * Creates the VendorBill of a posted GRN and its BILL journal. Taxable value = `invoiceValue`; GST starts at 0
   * (the accountant enters it from the paper invoice via A-C's bill edit, which reverses and re-posts). Due date =
   * bill date + the vendor's payment terms (the config default when the vendor has none). Idempotent per GRN. A GRN
   * with no invoice value creates nothing. When the bill date falls on a locked day, the journal is dated today.
   */
  async onGrnPosted(tx: Tx, grnId: string): Promise<void> {
    const grn = await this.repo.findGrn(tx, grnId);
    if (!grn) return;
    if (await this.repo.findBillByGrn(tx, grn.tenantId, grn.id)) return;
    const taxable = money(grn.invoiceValue);
    if (!taxable.gt(0)) return;

    const vendor = await this.repo.findVendor(tx, grn.vendorId);
    if (!vendor) throw apiError(404, 'VENDOR_NOT_FOUND', 'Vendor not found');
    const cfg = await this.config.get(grn.tenantId);
    const rows = await this.repo.grnLines(tx, grn.id);
    const liquor = await this.repo.liquorItemIds(tx, [...new Set(rows.map((r) => r.stockItemId))]);
    const inventory = inventorySplit(
      taxable,
      rows.map((r) => ({ liquor: liquor.has(r.stockItemId), value: D(r.invoicedQty).times(D(r.rate)) })),
    );

    const billDate = grn.invoiceDate ?? grn.receivedOn;
    const terms = vendor.paymentTermsDays > 0 ? vendor.paymentTermsDays : cfg.defaultPaymentTermsDays;
    const dueDate = toDateOnly(addDays(isoDate(billDate), terms));
    const createdById = grn.postedById ?? grn.createdById;
    const number = await this.ledger.nextDocNumber(tx, grn.tenantId, 'BILL');
    const bill = await this.repo.createBill(tx, {
      tenantId: grn.tenantId,
      outletId: grn.outletId,
      number,
      vendorId: grn.vendorId,
      grnId: grn.id,
      vendorInvoiceNo: grn.vendorInvoiceNo,
      billDate,
      dueDate,
      taxableValue: taxable,
      gstAmount: D(0),
      total: taxable,
      debitNotes: D(0),
      paid: D(0),
      status: 'OPEN',
      createdById,
    });

    await this.ledger.post(tx, {
      tenantId: grn.tenantId,
      outletId: grn.outletId,
      date: await this.openDate(tx, grn.tenantId, grn.outletId, toLedgerDate(billDate)),
      source: 'BILL',
      sourceId: bill.id,
      narration: `${number} · ${grn.number} · ${vendor.name}${grn.vendorInvoiceNo ? ` · Inv ${grn.vendorInvoiceNo}` : ''}`,
      lines: billLines({
        vendorId: vendor.id,
        inventory,
        gst: D(0),
        // No outlet GSTIN in the schema yet: intra-state unless both codes are known.
        interState: isInterState(vendor.gstin, null),
        memo: grn.number,
      }),
      createdById,
    });
  }

  // ---------------------------------------------------------------------------
  // Debit note (DEBIT_NOTE)
  // ---------------------------------------------------------------------------

  /**
   * Posts Dr AP (vendor) / Cr purchase returns for a debit note and adds it to its GRN's bill (`debitNotes`, status
   * recomputed). Idempotent per note: a second call changes nothing. A note whose GRN has no bill (a GRN posted
   * before Phase 7) still posts the journal.
   */
  async onDebitNote(tx: Tx, debitNoteId: string): Promise<void> {
    const dn = await this.repo.findDebitNote(tx, debitNoteId);
    if (!dn) return;
    if (await this.ledger.findBySource(tx, dn.tenantId, 'DEBIT_NOTE', dn.id)) return;
    const amount = money(dn.amount);
    if (!amount.gt(0)) return;

    const tz = await this.repo.outletTimezone(dn.outletId, tx);
    const noteDate = toDateOnly(businessDateFor(dn.createdAt, tz, '05:00'));
    await this.ledger.post(tx, {
      tenantId: dn.tenantId,
      outletId: dn.outletId,
      date: await this.openDate(tx, dn.tenantId, dn.outletId, noteDate),
      source: 'DEBIT_NOTE',
      sourceId: dn.id,
      narration: `${dn.number} · ${dn.reason}`.slice(0, 240),
      lines: debitNoteLines({ vendorId: dn.vendorId, amount, memo: dn.number }),
    });

    const bill = dn.grnId ? await this.repo.findBillByGrn(tx, dn.tenantId, dn.grnId) : null;
    if (bill) {
      const debitNotes = money(bill.debitNotes).plus(amount);
      await this.repo.updateBill(tx, bill.id, { debitNotes, status: billStatus(bill.total, debitNotes, bill.paid) });
    }
  }

  // ---------------------------------------------------------------------------
  // Day close (DAY_CLOSE + COGS + WASTAGE)
  // ---------------------------------------------------------------------------

  /**
   * Posts the three journals of a locked Z (sourceId = the DayClose id, each idempotent) and writes
   * `DayClose.journalId`. Never fails on an unbalanced day (see `buildDayCloseLines`); the warnings come back.
   */
  async onDayLocked(tx: Tx, dayCloseId: string): Promise<DayLockPosting> {
    const dc = await this.repo.findDayClose(tx, dayCloseId);
    if (!dc) throw apiError(404, 'DAY_CLOSE_NOT_FOUND', 'Day close not found');
    const empty: DayLockPosting = { journalId: null, cogsJournalId: null, wastageJournalId: null, warnings: [] };
    if (dc.kind !== 'Z') return empty;

    const date = isoDate(dc.businessDate);
    const createdById = dc.lockedById ?? dc.createdById;
    const outletId = dc.outletId;
    const tenantId = dc.tenantId;
    const result = { ...empty };

    const built = await this.buildDayCloseLines(tx, tenantId, outletId, dc.businessDate, dc);
    result.warnings = built.warnings;
    if (built.lines.length >= 2) {
      const entry = await this.ledger.post(tx, {
        tenantId,
        outletId,
        date,
        source: 'DAY_CLOSE',
        sourceId: dc.id,
        narration: `Sales ${date}`,
        lines: built.lines,
        createdById,
      });
      result.journalId = entry.id;
      await this.repo.setDayCloseJournal(tx, dc.id, entry.id);
    }

    const movements = await this.repo.movementsOfDay(tx, outletId, dc.businessDate, ['SALE', 'SALE_REVERSAL', 'WASTAGE']);
    if (movements.length > 0) {
      const liquor = await this.repo.liquorItemIds(tx, [...new Set(movements.map((m) => m.stockItemId))]);
      const values = movementValues(movements, liquor);
      const cogs = cogsLines(values.cogs);
      if (cogs.length >= 2) {
        const e = await this.ledger.post(tx, { tenantId, outletId, date, source: 'COGS', sourceId: dc.id, narration: `Cost of goods sold ${date}`, lines: cogs, createdById });
        result.cogsJournalId = e.id;
      }
      const wastage = wastageLines(values.wastage);
      if (wastage.length >= 2) {
        const e = await this.ledger.post(tx, { tenantId, outletId, date, source: 'WASTAGE', sourceId: dc.id, narration: `Wastage ${date}`, lines: wastage, createdById });
        result.wastageJournalId = e.id;
      }
    }
    return result;
  }

  /**
   * The DAY_CLOSE lines of one outlet-day. Reads the orders of the business window (the same window the Z report
   * uses), their live items per tax class, and their payments; the Z figures come from `dayClose` (counted and
   * expected cash, and `totals.net` for a cross-check). Revenue accounts come from the config
   * (`revenueAccountByTaxClass`, SALES_OTHER when unmapped or when the mapped account is no longer an active
   * postable income account). Returns warnings, never throws on an unbalanced day (residual to SUSPENSE).
   */
  async buildDayCloseLines(
    tx: Tx,
    tenantId: string,
    outletId: string,
    businessDate: Date | string,
    dayClose: Pick<DayCloseRow, 'totals' | 'cashCounted' | 'cashExpected'>,
  ): Promise<{ lines: PostLine[]; warnings: DayCloseWarning[]; facts: DayCloseFacts }> {
    const facts = await this.loadFacts(tx, outletId, isoDate(businessDate), dayClose);
    const cfg = await this.config.get(tenantId);

    const mapped = [...new Set(Object.values(cfg.revenueAccountByTaxClass))];
    const accounts = await this.repo.accountsByIds(tenantId, mapped, tx);
    const usable = new Set(accounts.filter((a) => a.active && !a.isGroup && a.type === 'INCOME').map((a) => a.id));
    const revenueFor = (taxClassId: string | null): Target => {
      const accountId = taxClassId ? cfg.revenueAccountByTaxClass[taxClassId] : undefined;
      return accountId && usable.has(accountId) ? { accountId } : { accountKey: 'SALES_OTHER' };
    };

    const built = dayCloseLinesFrom(facts, { revenueFor });
    const warnings = [...built.warnings];

    const totalsNet = (dayClose.totals as { net?: string | number } | null)?.net;
    if (totalsNet !== undefined && totalsNet !== null) {
      const ours = facts.orders
        .filter((o) => ['PAID', 'CLOSED', 'REFUNDED'].includes(o.status))
        .reduce((a, o) => a.plus(o.grandTotal), D(0));
      const diff = ours.minus(D(totalsNet)).abs();
      if (diff.gt(0.009)) {
        warnings.push({
          code: 'TOTALS_MISMATCH',
          message: `Orders add up to ${money(ours).toFixed(2)} but the Z report says ${money(totalsNet).toFixed(2)}`,
          amount: money(diff).toFixed(2),
        });
      }
    }
    return { lines: built.lines, warnings, facts };
  }

  private async loadFacts(
    tx: Tx,
    outletId: string,
    businessDate: string,
    dayClose: Pick<DayCloseRow, 'totals' | 'cashCounted' | 'cashExpected'>,
  ): Promise<DayCloseFacts> {
    const tz = await this.repo.outletTimezone(outletId, tx);
    const { start, end } = dayWindow(businessDate, tz);
    const orders = await this.repo.ordersInWindow(tx, outletId, start, end);
    const ids = orders.map((o) => o.id);
    const payments = ids.length ? await this.repo.paymentsOfOrders(tx, ids) : [];
    const items = ids.length ? await this.repo.itemsOfOrders(tx, ids) : [];

    const itemsByOrder = new Map<string, Map<string | null, Prisma.Decimal>>();
    const chargesByOrder = new Map<string, Prisma.Decimal>(); // Phase 10: packaging and delivery fee lines
    for (const it of items) {
      if (it.status === 'VOIDED') continue;
      if (isChargeItem(it)) {
        chargesByOrder.set(it.orderId, (chargesByOrder.get(it.orderId) ?? D(0)).plus(D(it.grossAmount).minus(D(it.discountAmount))));
        continue;
      }
      const perClass = itemsByOrder.get(it.orderId) ?? new Map<string | null, Prisma.Decimal>();
      perClass.set(it.taxClassId, (perClass.get(it.taxClassId) ?? D(0)).plus(D(it.grossAmount).minus(D(it.discountAmount))));
      itemsByOrder.set(it.orderId, perClass);
    }

    const totalsExpected = (dayClose.totals as { cashExpected?: string | number } | null)?.cashExpected;
    return {
      orders: orders.map((o) => ({
        id: o.id,
        status: o.status,
        customerId: o.customerId,
        serviceCharge: D(o.serviceCharge),
        roundOff: D(o.roundOff),
        grandTotal: D(o.grandTotal),
        tax: readTax(o.taxBreakdown),
        charges: chargesByOrder.get(o.id) ?? D(0),
        itemsByClass: [...(itemsByOrder.get(o.id) ?? new Map<string | null, Prisma.Decimal>()).entries()].map(([taxClassId, net]) => ({ taxClassId, net })),
      })),
      payments: payments.map((p) => ({
        orderId: p.orderId,
        method: p.paymentMethod,
        amount: D(p.amount),
        tip: D(p.tipAmount),
        status: p.status,
        reference: p.reference,
      })),
      cashCounted: dayClose.cashCounted ? D(dayClose.cashCounted) : null,
      cashExpected: dayClose.cashExpected
        ? D(dayClose.cashExpected)
        : totalsExpected !== undefined && totalsExpected !== null
          ? D(totalsExpected)
          : null,
    };
  }
}

/** `Order.taxBreakdown` is `[{ name, rate, amount }]` (amounts are strings); anything else reads as no tax. */
export function readTax(json: Prisma.JsonValue | null): { name: string; amount: Prisma.Decimal }[] {
  if (!Array.isArray(json)) return [];
  const out: { name: string; amount: Prisma.Decimal }[] = [];
  for (const t of json as unknown[]) {
    const r = t as { name?: unknown; amount?: unknown };
    if (typeof r?.name !== 'string' || r.amount === undefined || r.amount === null) continue;
    out.push({ name: r.name, amount: D(r.amount as string | number) });
  }
  return out;
}
