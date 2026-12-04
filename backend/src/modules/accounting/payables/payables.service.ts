import { Injectable, Optional } from '@nestjs/common';
import { BillStatus, Prisma, VendorBill } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { AccountingConfigService } from '../../accounting-config/accounting-config.service';
import { AccountingSetupService } from '../../accounting-config/accounting-setup.service';
import { AccountingHooks } from '../accounting-hooks';
import { ageingBuckets, allocatePayment, AgeingBuckets, isoDate, money, splitGstAmount } from '../accounting-math';
import { LedgerService } from '../ledger.service';
import {
  AgeingQueryDto,
  BillQueryDto,
  CreateBillDto,
  CreateVendorPaymentDto,
  UpdateBillDto,
  VendorPaymentQueryDto,
} from './dto/payables.dto';
import { billStatus } from '../posting-rules';
import { addDays, BaseLine, billOutstanding, daysBetween, scaleBase } from './payables-math';
import { PayablesRepository } from './payables.repository';

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);

export interface BillView {
  id: string;
  number: string;
  outletId: string;
  vendorId: string;
  vendorName: string;
  grnId: string | null;
  vendorInvoiceNo: string | null;
  billDate: string;
  dueDate: string;
  taxableValue: string;
  gstAmount: string;
  total: string;
  debitNotes: string;
  paid: string;
  outstanding: string;
  status: BillStatus;
  /** Days past the due date (0 while not yet due or when nothing is outstanding). */
  daysOverdue: number;
  notes: string | null;
  createdAt: string;
}

type AgeingView = Record<keyof AgeingBuckets, string>;
const ageingView = (a: AgeingBuckets): AgeingView => ({
  current: a.current.toFixed(2),
  d1_30: a.d1_30.toFixed(2),
  d31_60: a.d31_60.toFixed(2),
  d61_90: a.d61_90.toFixed(2),
  d90p: a.d90p.toFixed(2),
});
const sumBuckets = (a: AgeingBuckets) => a.current.plus(a.d1_30).plus(a.d31_60).plus(a.d61_90).plus(a.d90p);

/**
 * Vendor bills (edit, manual bills), vendor payments with allocation, and AP ageing (PLAN 2.6).
 * Bills from a GRN are created by A-B (`AccountingHooks.onGrnPosted`); this service owns everything after that.
 * Journals: BILL (manual bill and edit re-post), VENDOR_PAYMENT. An edit is reverse + post under the same sourceId
 * (the ledger retires the reversed entry's sourceId).
 */
@Injectable()
export class PayablesService {
  constructor(
    private repo: PayablesRepository,
    private ledger: LedgerService,
    private config: AccountingConfigService,
    private setup: AccountingSetupService,
    @Optional() private hooks?: AccountingHooks,
  ) {}

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /accounting/bills */
  async list(q: BillQueryDto, auth: AuthUser) {
    const rows = await this.repo.listBills({
      status: q.status as BillStatus | undefined,
      vendorId: q.vendorId,
      dueBefore: q.dueBefore ? toDateOnly(q.dueBefore) : undefined,
    });
    const today = await this.today(auth.outletId);
    const names = await this.repo.vendorNames([...new Set(rows.map((r) => r.vendorId))]);
    const data = rows.map((r) => this.view(r, names.get(r.vendorId) ?? '', today));
    const open = rows.filter((r) => r.status === 'OPEN' || r.status === 'PARTLY_PAID');
    const ageing = ageingBuckets(open.map((r) => ({ dueDate: r.dueDate, outstanding: billOutstanding(r) })), today);
    return { data, ageing: ageingView(ageing) };
  }

  /** GET /accounting/bills/:id: the bill with its allocations, debit notes and GRN link. */
  async detail(id: string, auth: AuthUser) {
    const bill = await this.mustFindBill(id);
    const today = await this.today(auth.outletId);
    const [names, allocations, debitNotes, grn] = await Promise.all([
      this.repo.vendorNames([bill.vendorId]),
      this.repo.allocationsOfBill(bill.id),
      bill.grnId ? this.repo.debitNotesOfGrn(bill.grnId) : Promise.resolve([]),
      bill.grnId ? this.repo.findGrn(bill.grnId) : Promise.resolve(null),
    ]);
    return {
      ...this.view(bill, names.get(bill.vendorId) ?? '', today),
      allocations: allocations.map((a) => ({
        paymentId: a.paymentId,
        paymentNumber: a.payment.number,
        date: isoDate(a.payment.date),
        mode: a.payment.mode,
        reference: a.payment.reference,
        amount: a.amount.toFixed(2),
      })),
      debitNoteList: debitNotes.map((d) => ({ id: d.id, number: d.number, amount: d.amount.toFixed(2), reason: d.reason, status: d.status })),
      grn: grn ? { id: grn.id, number: grn.number } : null,
    };
  }

  /** GET /accounting/payables/ageing: per vendor buckets and a total. */
  async ageing(q: AgeingQueryDto, auth: AuthUser) {
    const asOf = q.asOf ?? (await this.today(auth.outletId));
    const rows = await this.repo.openBills();
    const names = await this.repo.vendorNames([...new Set(rows.map((r) => r.vendorId))]);
    const byVendor = new Map<string, VendorBill[]>();
    for (const r of rows) byVendor.set(r.vendorId, [...(byVendor.get(r.vendorId) ?? []), r]);
    const items = (bills: VendorBill[]) => bills.map((b) => ({ dueDate: b.dueDate, outstanding: billOutstanding(b) }));
    const vendors = [...byVendor.entries()]
      .map(([vendorId, bills]) => {
        const b = ageingBuckets(items(bills), asOf);
        return { vendorId, vendorName: names.get(vendorId) ?? '', ...ageingView(b), total: sumBuckets(b).toFixed(2), bills: bills.length };
      })
      .filter((v) => D(v.total).gt(0))
      .sort((a, b) => a.vendorName.localeCompare(b.vendorName));
    const all = ageingBuckets(items(rows), asOf);
    return { asOf, vendors, totals: { ...ageingView(all), total: sumBuckets(all).toFixed(2) } };
  }

  /** GET /accounting/vendor-payments */
  async listPayments(q: VendorPaymentQueryDto) {
    const rows = await this.repo.listPayments({
      vendorId: q.vendorId,
      from: q.from ? toDateOnly(q.from) : undefined,
      to: q.to ? toDateOnly(q.to) : undefined,
    });
    const names = await this.repo.vendorNames([...new Set(rows.map((r) => r.vendorId))]);
    const bills = await this.repo.billNumbers([...new Set(rows.flatMap((r) => r.allocations.map((a) => a.billId)))]);
    const billNo = new Map(bills.map((b) => [b.id, b.number]));
    return {
      data: rows.map((p) => ({
        id: p.id,
        number: p.number,
        vendorId: p.vendorId,
        vendorName: names.get(p.vendorId) ?? '',
        date: isoDate(p.date),
        amount: p.amount.toFixed(2),
        paidFrom: p.paidFrom,
        mode: p.mode,
        reference: p.reference,
        allocations: p.allocations.map((a) => ({ billId: a.billId, billNumber: billNo.get(a.billId) ?? '', amount: a.amount.toFixed(2) })),
      })),
    };
  }

  // ===========================================================================
  // Bills: manual bill and edit
  // ===========================================================================

  /**
   * POST /accounting/bills: a bill without a GRN (services, rent). Dr the chosen account + GST input / Cr AP.
   * Journal source BILL, sourceId = the bill id.
   */
  async createManual(dto: CreateBillDto, auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId);
    const vendor = await this.repo.findVendor(dto.vendorId);
    if (!vendor) throw apiError(404, 'VENDOR_NOT_FOUND', 'Vendor not found');
    const account = await this.repo.findAccount(dto.accountId);
    if (!account || account.isGroup || !account.active || (account.type !== 'EXPENSE' && account.type !== 'ASSET')) {
      throw apiError(400, 'BILL_ACCOUNT_INVALID', 'Choose an active expense (or inventory) account for the bill', { field: 'accountId' });
    }
    const invoiceNo = dto.vendorInvoiceNo?.trim() || null;
    if (invoiceNo) {
      const dup = await this.repo.findBillByInvoice(vendor.id, invoiceNo);
      if (dup) throw apiError(409, 'DUPLICATE_INVOICE', `Invoice ${invoiceNo} is already on ${dup.number}`, { billId: dup.id });
    }
    const taxable = money(dto.taxableValue);
    const gst = money(dto.gstAmount);
    const billDate = toDateOnly(dto.billDate);
    const cfg = await this.config.get(auth.tenantId);
    const terms = vendor.paymentTermsDays ?? cfg.defaultPaymentTermsDays;
    const dueDate = dto.dueDate ? toDateOnly(dto.dueDate) : addDays(billDate, terms);
    if (dueDate.getTime() < billDate.getTime()) throw apiError(400, 'DUE_BEFORE_BILL', 'The due date is before the bill date', { field: 'dueDate' });
    await this.hooks?.assertOpen(auth.outletId, billDate);

    const saved = await this.repo.transaction(async (tx) => {
      const number = await this.ledger.nextDocNumber(tx, auth.tenantId, 'BILL');
      const total = taxable.plus(gst);
      const bill = await this.repo.createBill(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        number,
        vendorId: vendor.id,
        grnId: null,
        vendorInvoiceNo: invoiceNo,
        billDate,
        dueDate,
        taxableValue: taxable,
        gstAmount: gst,
        total,
        status: 'OPEN',
        notes: dto.notes?.trim() || null,
        createdById: auth.userId,
      });
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date: billDate,
        source: 'BILL',
        sourceId: bill.id,
        narration: `Bill ${bill.number} · ${vendor.name}${invoiceNo ? ` · inv ${invoiceNo}` : ''}`,
        lines: this.billLines({ base: [{ accountId: account.id, amount: taxable }], gst, interState: dto.interState === true, total, vendorId: vendor.id, vendorName: vendor.name }),
      });
      return bill;
    });
    return this.detail(saved.id, auth);
  }

  /**
   * PATCH /accounting/bills/:id. Header fields change in place; when the taxable value, GST or bill date change the
   * BILL journal is re-posted (reverse the live entry, post the new amounts under the same sourceId).
   * Refused when the new payable (total less debit notes) is below what is already paid (`BILL_BELOW_PAID`).
   */
  async update(id: string, dto: UpdateBillDto, auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId);
    const updated = await this.repo.transaction(async (tx) => {
      await this.repo.lockBills(tx, [id]);
      const bill = await this.repo.findBill(id, tx);
      if (!bill) throw apiError(404, 'BILL_NOT_FOUND', 'Bill not found');
      if (bill.status === 'CANCELLED') throw apiError(409, 'BILL_CANCELLED', 'This bill is cancelled');

      const taxable = dto.taxableValue !== undefined ? money(dto.taxableValue) : bill.taxableValue;
      const gst = dto.gstAmount !== undefined ? money(dto.gstAmount) : bill.gstAmount;
      const billDate = dto.billDate ? toDateOnly(dto.billDate) : bill.billDate;
      let dueDate = bill.dueDate;
      if (dto.dueDate) dueDate = toDateOnly(dto.dueDate);
      else if (dto.billDate) dueDate = addDays(billDate, daysBetween(bill.billDate, bill.dueDate)); // keep the terms
      if (dueDate.getTime() < billDate.getTime()) throw apiError(400, 'DUE_BEFORE_BILL', 'The due date is before the bill date', { field: 'dueDate' });

      const total = taxable.plus(gst);
      const payable = total.minus(bill.debitNotes);
      if (payable.lt(bill.paid)) {
        throw apiError(400, 'BILL_BELOW_PAID', 'The bill cannot be less than what is already paid', {
          paid: bill.paid.toFixed(2),
          minimumTotal: bill.paid.plus(bill.debitNotes).toFixed(2),
        });
      }

      const amountsChanged =
        !taxable.eq(bill.taxableValue) || !gst.eq(bill.gstAmount) || billDate.getTime() !== bill.billDate.getTime();
      if (amountsChanged) {
        await this.hooks?.assertOpen(bill.outletId, bill.billDate);
        if (billDate.getTime() !== bill.billDate.getTime()) await this.hooks?.assertOpen(bill.outletId, billDate);
      }

      const next = await this.repo.updateBill(tx, bill.id, {
        vendorInvoiceNo: dto.vendorInvoiceNo !== undefined ? dto.vendorInvoiceNo.trim() || null : undefined,
        billDate,
        dueDate,
        taxableValue: taxable,
        gstAmount: gst,
        total,
        status: billStatus(total, bill.debitNotes, bill.paid),
        notes: dto.notes !== undefined ? dto.notes.trim() || null : undefined,
      });

      if (amountsChanged) await this.repost(tx, next, dto.interState, auth);
      return next;
    });
    return this.detail(updated.id, auth);
  }

  /**
   * Reverse the live BILL journal (if any) and post the bill's current amounts under the same (source, sourceId = bill
   * id): `LedgerService.reverse` retires the old pair, so the new post creates a fresh entry.
   */
  private async repost(tx: Prisma.TransactionClient, bill: VendorBill, interStateOverride: boolean | undefined, auth: AuthUser) {
    const live = await this.ledger.findBySource(tx, auth.tenantId, 'BILL', bill.id);
    const base: BaseLine[] = [];
    let wasInterState = false;
    if (live) {
      const accounts = new Map((await this.repo.accountsByIds(live.lines.map((l) => l.accountId), tx)).map((a) => [a.id, a.systemKey ?? '']));
      for (const l of live.lines) {
        if (!l.debit.gt(0)) continue;
        const key = accounts.get(l.accountId) ?? '';
        if (key.startsWith('GST_INPUT')) {
          if (key === 'GST_INPUT_IGST') wasInterState = true;
          continue;
        }
        base.push({ accountId: l.accountId, amount: l.debit });
      }
      await this.ledger.reverse(tx, live.id, `Bill ${bill.number} edited`);
    }
    const names = await this.repo.vendorNames([bill.vendorId]);
    const scaled = scaleBase(base, bill.taxableValue);
    await this.ledger.post(tx, {
      tenantId: auth.tenantId,
      outletId: bill.outletId,
      date: bill.billDate,
      source: 'BILL',
      sourceId: bill.id,
      narration: `Bill ${bill.number} · ${names.get(bill.vendorId) ?? ''} (edited)`,
      createdById: auth.userId,
      lines: this.billLines({
        base: scaled,
        // No journal to learn the account from (bill never posted): inventory for a GRN bill, suspense otherwise.
        fallbackKey: bill.grnId ? 'INVENTORY_OTHER' : 'SUSPENSE',
        taxable: bill.taxableValue,
        gst: bill.gstAmount,
        interState: interStateOverride ?? wasInterState,
        total: bill.total,
        vendorId: bill.vendorId,
        vendorName: names.get(bill.vendorId) ?? '',
      }),
    });
  }

  /** Debit lines (accounts or the fallback key), GST input split, credit AP for the whole total. */
  private billLines(p: {
    base: BaseLine[];
    fallbackKey?: string;
    taxable?: Prisma.Decimal;
    gst: Prisma.Decimal;
    interState: boolean;
    total: Prisma.Decimal;
    vendorId: string;
    vendorName: string;
  }) {
    const lines: {
      accountKey?: string;
      accountId?: string;
      debit?: Prisma.Decimal;
      credit?: Prisma.Decimal;
      partyType?: 'VENDOR';
      partyId?: string;
      memo?: string;
    }[] = [];
    if (p.base.length) {
      for (const b of p.base) lines.push({ accountId: b.accountId, debit: b.amount });
    } else {
      lines.push({ accountKey: p.fallbackKey ?? 'SUSPENSE', debit: p.taxable ?? p.total.minus(p.gst) });
    }
    if (p.gst.gt(0)) {
      const g = splitGstAmount(p.gst, p.interState);
      if (g.cgst.gt(0)) lines.push({ accountKey: 'GST_INPUT_CGST', debit: g.cgst });
      if (g.sgst.gt(0)) lines.push({ accountKey: 'GST_INPUT_SGST', debit: g.sgst });
      if (g.igst.gt(0)) lines.push({ accountKey: 'GST_INPUT_IGST', debit: g.igst });
    }
    lines.push({ accountKey: 'AP', credit: p.total, partyType: 'VENDOR', partyId: p.vendorId, memo: p.vendorName });
    return lines;
  }

  // ===========================================================================
  // Vendor payments
  // ===========================================================================

  /**
   * POST /accounting/vendor-payments. Explicit allocations first, the rest oldest due first (`allocatePayment`);
   * `OVERPAYMENT` when the amount exceeds what the vendor is owed. The vendor's open bills are row-locked, so two
   * payments cannot allocate the same outstanding. Journal: Dr AP (vendor) / Cr the paidFrom account. A cash payment
   * also leaves the drawer: a PAID_OUT cash movement (no journal of its own) keeps expected cash right.
   */
  async createPayment(dto: CreateVendorPaymentDto, auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId);
    const vendor = await this.repo.findVendor(dto.vendorId);
    if (!vendor) throw apiError(404, 'VENDOR_NOT_FOUND', 'Vendor not found');
    const date = toDateOnly(dto.date);
    const amount = money(dto.amount);
    await this.hooks?.assertOpen(auth.outletId, date);

    const paymentId = await this.repo.transaction(async (tx) => {
      await this.repo.lockOpenBillsOfVendor(tx, vendor.id);
      const open = await this.repo.openBillsOfVendor(tx, vendor.id);
      const allocations = allocatePayment(
        amount,
        open.map((b) => ({ id: b.id, outstanding: billOutstanding(b), dueDate: b.dueDate })),
        dto.allocations?.map((a) => ({ billId: a.billId, amount: a.amount })),
      );
      const number = await this.ledger.nextDocNumber(tx, auth.tenantId, 'VP');
      const payment = await this.repo.createPayment(tx, {
        tenantId: auth.tenantId,
        number,
        vendorId: vendor.id,
        date,
        amount,
        paidFrom: dto.paidFrom,
        mode: dto.mode,
        reference: dto.reference?.trim() || null,
        createdById: auth.userId,
      });
      await this.repo.createAllocations(tx, allocations.map((a) => ({ paymentId: payment.id, billId: a.billId, amount: a.amount })));

      const byId = new Map(open.map((b) => [b.id, b]));
      for (const a of allocations) {
        const b = byId.get(a.billId)!;
        const paid = b.paid.plus(a.amount);
        await this.repo.updateBill(tx, b.id, { paid, status: billStatus(b.total, b.debitNotes, paid) });
      }

      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date,
        source: 'VENDOR_PAYMENT',
        sourceId: payment.id,
        narration: `Payment ${payment.number} · ${vendor.name} · ${dto.mode}${dto.reference ? ` ${dto.reference}` : ''}`,
        lines: [
          { accountKey: 'AP', debit: amount, partyType: 'VENDOR', partyId: vendor.id, memo: vendor.name },
          { accountKey: dto.paidFrom, credit: amount },
        ],
      });

      if (dto.paidFrom === 'CASH') {
        await this.repo.createDrawerMovement(tx, {
          tenantId: auth.tenantId,
          outletId: auth.outletId,
          businessDate: date,
          type: 'PAID_OUT',
          amount,
          reason: `Vendor payment ${payment.number} · ${vendor.name}`,
          counterKey: 'AP',
          refType: 'VENDOR_PAYMENT',
          refId: payment.id,
          createdById: auth.userId,
        });
      }
      return payment.id;
    });

    const { data } = await this.listPayments({ vendorId: vendor.id });
    return data.find((p) => p.id === paymentId) ?? { id: paymentId };
  }

  // ===========================================================================

  private view(b: VendorBill, vendorName: string, today: string): BillView {
    const outstanding = billOutstanding(b);
    const late = outstanding.gt(0) ? daysBetween(b.dueDate, toDateOnly(today)) : 0;
    return {
      id: b.id,
      number: b.number,
      outletId: b.outletId,
      vendorId: b.vendorId,
      vendorName,
      grnId: b.grnId,
      vendorInvoiceNo: b.vendorInvoiceNo,
      billDate: isoDate(b.billDate),
      dueDate: isoDate(b.dueDate),
      taxableValue: b.taxableValue.toFixed(2),
      gstAmount: b.gstAmount.toFixed(2),
      total: b.total.toFixed(2),
      debitNotes: b.debitNotes.toFixed(2),
      paid: b.paid.toFixed(2),
      outstanding: outstanding.toFixed(2),
      status: b.status,
      daysOverdue: Math.max(0, late),
      notes: b.notes,
      createdAt: b.createdAt.toISOString(),
    };
  }

  private async mustFindBill(id: string): Promise<VendorBill> {
    const bill = await this.repo.findBill(id);
    if (!bill) throw apiError(404, 'BILL_NOT_FOUND', 'Bill not found');
    return bill;
  }

  private async today(outletId: string): Promise<string> {
    return businessDateFor(new Date(), await this.repo.outletTimezone(outletId), '05:00');
  }
}
