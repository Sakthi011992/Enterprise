import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { isoDate, money } from './accounting-math';
import { AccountingHooks, SupplyPoster } from './accounting-hooks';
import { AccountingRepository, Tx } from './accounting.repository';
import { LedgerService } from './ledger.service';
import { PostLine } from './posting-rules';
import { SupplyPostingRepository } from './supply-posting.repository';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);
const D = (v: Dec | number | string | null | undefined): Dec => new Prisma.Decimal(v ?? 0);

// ---------------------------------------------------------------------------
// Pure rules (PLAN 2.5 journals). No I/O: every function turns amounts into balanced lines.
// ---------------------------------------------------------------------------

export interface SupplyLineFacts {
  liquor: boolean;
  unitCost: Dec;
  /** Billed unit price (franchise); null for company outlets. */
  unitPrice: Dec | null;
  qtyDispatched: Dec;
  qtyReceived: Dec;
}

export interface Bucket {
  liquor: Dec;
  other: Dec;
}

export interface SupplyTotals {
  /** Cost of what left the supplier (per line qty x unitCost, 2 dp). */
  dispatched: Bucket;
  /** Cost of what arrived. */
  received: Bucket;
  /** dispatched - received per line, so clearing nets to exactly 0 whatever the rounding. */
  short: Bucket;
  /** Billed value of what arrived (franchise), per line qty x unitPrice, 2 dp. */
  billed: Bucket;
}

const bucketSum = (b: Bucket): Dec => b.liquor.plus(b.other);

/** Per-line 2 dp rounding, then bucketed by liquor / other. */
export function supplyTotals(lines: SupplyLineFacts[]): SupplyTotals {
  const t: SupplyTotals = {
    dispatched: { liquor: ZERO, other: ZERO },
    received: { liquor: ZERO, other: ZERO },
    short: { liquor: ZERO, other: ZERO },
    billed: { liquor: ZERO, other: ZERO },
  };
  const add = (b: Bucket, liquor: boolean, v: Dec): void => {
    if (liquor) b.liquor = b.liquor.plus(v);
    else b.other = b.other.plus(v);
  };
  for (const l of lines) {
    const dispatched = money(l.qtyDispatched.times(l.unitCost));
    const received = money(l.qtyReceived.times(l.unitCost));
    add(t.dispatched, l.liquor, dispatched);
    add(t.received, l.liquor, received);
    add(t.short, l.liquor, dispatched.minus(received));
    if (l.unitPrice) add(t.billed, l.liquor, money(l.qtyReceived.times(l.unitPrice)));
  }
  return t;
}

const dr = (accountKey: string, amount: Dec, memo?: string): PostLine[] => {
  const a = money(amount);
  return a.gt(0) ? [{ accountKey, debit: a, ...(memo ? { memo } : {}) }] : [];
};
const cr = (accountKey: string, amount: Dec, memo?: string): PostLine[] => {
  const a = money(amount);
  return a.gt(0) ? [{ accountKey, credit: a, ...(memo ? { memo } : {}) }] : [];
};

/** Dispatch at the supplier: Dr INTER_OUTLET_CLEARING / Cr INVENTORY_LIQUOR, INVENTORY_OTHER. */
export function dispatchLines(t: SupplyTotals, memo: string): PostLine[] {
  return [
    ...dr('INTER_OUTLET_CLEARING', bucketSum(t.dispatched), memo),
    ...cr('INVENTORY_LIQUOR', t.dispatched.liquor, memo),
    ...cr('INVENTORY_OTHER', t.dispatched.other, memo),
  ];
}

/** Receipt at a company outlet: Dr INVENTORY_* / Cr INTER_OUTLET_CLEARING for the received cost. */
export function companyReceiptLines(t: SupplyTotals, memo: string): PostLine[] {
  return [
    ...dr('INVENTORY_LIQUOR', t.received.liquor, memo),
    ...dr('INVENTORY_OTHER', t.received.other, memo),
    ...cr('INTER_OUTLET_CLEARING', bucketSum(t.received), memo),
  ];
}

/** Shortage at the supplier: Dr WASTAGE / Cr INTER_OUTLET_CLEARING. */
export function shortageLines(t: SupplyTotals, memo: string): PostLine[] {
  return [...dr('WASTAGE', bucketSum(t.short), memo), ...cr('INTER_OUTLET_CLEARING', bucketSum(t.short), memo)];
}

export interface SupplyBill {
  subtotal: Dec;
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
}

/**
 * Franchise supply, franchisor side: Dr FRANCHISE_RECEIVABLE total / Cr SUPPLY_SALES subtotal / Cr GST output;
 * plus the cost of goods: Dr COGS_* received cost / Cr INTER_OUTLET_CLEARING.
 */
export function franchiseBillLines(t: SupplyTotals, bill: SupplyBill, memo: string): PostLine[] {
  const total = bill.subtotal.plus(bill.cgst).plus(bill.sgst).plus(bill.igst);
  return [
    ...dr('FRANCHISE_RECEIVABLE', total, memo),
    ...cr('SUPPLY_SALES', bill.subtotal, memo),
    ...cr('GST_OUTPUT_CGST', bill.cgst, memo),
    ...cr('GST_OUTPUT_SGST', bill.sgst, memo),
    ...cr('GST_OUTPUT_IGST', bill.igst, memo),
    ...dr('COGS_LIQUOR', t.received.liquor, memo),
    ...dr('COGS_OTHER', t.received.other, memo),
    ...cr('INTER_OUTLET_CLEARING', bucketSum(t.received), memo),
  ];
}

/** Franchise supply, franchisee side: Dr INVENTORY_* (billed value) + GST input / Cr FRANCHISOR_PAYABLE total. */
export function franchiseMirrorLines(t: SupplyTotals, bill: SupplyBill, memo: string): PostLine[] {
  const total = bill.subtotal.plus(bill.cgst).plus(bill.sgst).plus(bill.igst);
  return [
    ...dr('INVENTORY_LIQUOR', t.billed.liquor, memo),
    ...dr('INVENTORY_OTHER', t.billed.other, memo),
    ...dr('GST_INPUT_CGST', bill.cgst, memo),
    ...dr('GST_INPUT_SGST', bill.sgst, memo),
    ...dr('GST_INPUT_IGST', bill.igst, memo),
    ...cr('FRANCHISOR_PAYABLE', total, memo),
  ];
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/**
 * Posts the supply journals (PLAN 2.5). Bound into `AccountingHooks.bindSupplyPoster` on module init and called
 * from the indent service inside its transaction. Each journal is idempotent on (source, sourceId), and a locked
 * day moves the journal to today (the same rule as `AccountingPostingService.onGrnPosted`).
 */
@Injectable()
export class SupplyPostingService extends SupplyPoster implements OnModuleInit {
  private readonly logger = new Logger(SupplyPostingService.name);

  constructor(
    private repo: SupplyPostingRepository,
    private acct: AccountingRepository,
    private ledger: LedgerService,
    private hooks: AccountingHooks,
  ) {
    super();
  }

  onModuleInit(): void {
    this.hooks.bindSupplyPoster(this);
  }

  async onIndentDispatched(tx: Tx, indentId: string): Promise<void> {
    const indent = await this.repo.findIndent(tx, indentId);
    if (!indent || !indent.dispatchedAt) return;
    const t = await this.totals(tx, indent);
    const lines = dispatchLines(t, indent.number);
    if (lines.length < 2) return;
    await this.ledger.post(tx, {
      tenantId: indent.tenantId,
      outletId: indent.fromOutletId,
      date: await this.openDate(tx, indent.fromOutletId, indent.dispatchedAt),
      source: 'INTER_OUTLET',
      sourceId: `${indent.id}:out`,
      narration: `${indent.number} dispatched to ${indent.toOutlet.name}`,
      lines,
      createdById: indent.dispatchedById,
    });
  }

  async onIndentReceived(tx: Tx, indentId: string): Promise<void> {
    const indent = await this.repo.findIndent(tx, indentId);
    if (!indent || !indent.receivedAt) return;
    const t = await this.totals(tx, indent);
    const createdById = indent.receivedById;
    const supplierDate = await this.openDate(tx, indent.fromOutletId, indent.receivedAt);
    const requesterDate = await this.openDate(tx, indent.toOutletId, indent.receivedAt);
    const base = { tenantId: indent.tenantId, createdById };

    if (!indent.isFranchise) {
      const lines = companyReceiptLines(t, indent.number);
      if (lines.length >= 2) {
        await this.ledger.post(tx, {
          ...base,
          outletId: indent.toOutletId,
          date: requesterDate,
          source: 'INTER_OUTLET',
          sourceId: `${indent.id}:in`,
          narration: `${indent.number} received from ${indent.fromOutlet.name}`,
          lines,
        });
      }
    } else {
      const bill: SupplyBill = {
        subtotal: money(indent.subtotal),
        cgst: money(indent.cgst),
        sgst: money(indent.sgst),
        igst: money(indent.igst),
      };
      const billLines = franchiseBillLines(t, bill, indent.supplyInvoiceNo ?? indent.number);
      if (billLines.length >= 2) {
        await this.ledger.post(tx, {
          ...base,
          outletId: indent.fromOutletId,
          date: supplierDate,
          source: 'FRANCHISE_SUPPLY',
          sourceId: `${indent.id}:bill`,
          narration: `${indent.supplyInvoiceNo ?? indent.number} supply to ${indent.toOutlet.name}`,
          lines: billLines,
        });
      }
      const mirror = franchiseMirrorLines(t, bill, indent.supplyInvoiceNo ?? indent.number);
      if (mirror.length >= 2) {
        await this.ledger.post(tx, {
          ...base,
          outletId: indent.toOutletId,
          date: requesterDate,
          source: 'FRANCHISE_SUPPLY',
          sourceId: `${indent.id}:mirror`,
          narration: `${indent.supplyInvoiceNo ?? indent.number} supply from ${indent.fromOutlet.name}`,
          lines: mirror,
        });
      }
    }

    const short = shortageLines(t, indent.number);
    if (short.length >= 2) {
      await this.ledger.post(tx, {
        ...base,
        outletId: indent.fromOutletId,
        date: supplierDate,
        source: 'INTER_OUTLET',
        sourceId: `${indent.id}:short`,
        narration: `${indent.number} shortage at ${indent.toOutlet.name}`,
        lines: short,
      });
    }
  }

  private async totals(
    tx: Tx,
    indent: {
      lines: {
        stockItemId: string;
        unitCost: Dec | null;
        unitPrice: Dec | null;
        qtyDispatched: Dec | null;
        qtyReceived: Dec | null;
      }[];
    },
  ): Promise<SupplyTotals> {
    const liquor = await this.acct.liquorItemIds(tx, [...new Set(indent.lines.map((l) => l.stockItemId))]);
    return supplyTotals(
      indent.lines.map((l) => ({
        liquor: liquor.has(l.stockItemId),
        unitCost: D(l.unitCost),
        unitPrice: l.unitPrice ? D(l.unitPrice) : null,
        qtyDispatched: D(l.qtyDispatched),
        // Before the receipt (the dispatch journal) nothing has been received.
        qtyReceived: D(l.qtyReceived),
      })),
    );
  }

  /** The business date of `at` in the outlet's timezone, or today when that day is locked. */
  private async openDate(tx: Tx, outletId: string, at: Date): Promise<Date> {
    const tz = await this.acct.outletTimezone(outletId, tx);
    const preferred = toDateOnly(businessDateFor(at, tz, '05:00'));
    if (!(await this.acct.isDayLocked(outletId, preferred, tx))) return preferred;
    const today = toDateOnly(businessDateFor(new Date(), tz, '05:00'));
    this.logger.warn(`${isoDate(preferred)} is locked for outlet ${outletId}; posting supply journal on ${isoDate(today)}`);
    return today;
  }
}
