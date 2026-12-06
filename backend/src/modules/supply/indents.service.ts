import { Injectable, Optional } from '@nestjs/common';
import { IndentStatus, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AccessLevel, PermissionKey } from '../../common/permissions/catalog';
import { AccountingHooks } from '../accounting/accounting-hooks';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { decimalInput, dateInput, invalidField } from '../inventory/decimal-input';
import { ledgerContext, publishLedgerEvents } from '../inventory/ledger-context';
import { qty3, userName } from '../inventory/inventory-views';
import { supplyLine, suggestFromPar } from '../multi-outlet/multi-outlet-math';
import { MultiOutletConfigService } from '../multi-outlet/multi-outlet-config.service';
import { PermissionsService } from '../personas/permissions.service';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent, RealtimeEvent } from '../realtime/realtime.types';
import { DocumentNumberRepository } from '../stock-core/document-number.repository';
import { nextDocNumber } from '../stock-core/stock-math';
import { MovementInput, StockLedgerService } from '../stock-core/stock-ledger.service';
import {
  AcceptIndentDto,
  BoardQueryDto,
  CreateIndentDto,
  DispatchIndentDto,
  IndentListQueryDto,
  ReceiveIndentDto,
  RejectIndentDto,
  SuggestQueryDto,
  UpdateIndentDto,
} from './dto/supply.dto';
import { billIndent, liquorBlocked, stateCodeOf } from './supply-rules';
import { IndentDetail, IndentSummary, indentDetail, indentSummary, Lookups, OutletRef, PickListRow } from './supply-views';
import { IndentRow, ItemRow, SupplyRepository } from './supply.repository';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

interface NormalLine {
  stockItemId: string;
  qty: Dec;
  note: string | null;
}

/**
 * Indents: stock requests from an outlet to a supplier outlet (usually the central kitchen), PLAN 2.5.
 * One indent = one dispatch (D-9). Company outlets move stock at cost through the inter-outlet clearing account
 * (D-6); franchise outlets are billed cost + markup + GST on the received quantity. Every state change is one
 * transaction: the status move (guarded in SQL), stock movements, journals and the audit row commit together.
 */
@Injectable()
export class IndentsService {
  constructor(
    private repo: SupplyRepository,
    private docs: DocumentNumberRepository,
    private ledger: StockLedgerService,
    private realtime: RealtimeService,
    private config: MultiOutletConfigService,
    private perms: PermissionsService,
    private audit: AuditTrailService,
    @Optional() private hooks?: AccountingHooks,
  ) {}

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  async list(q: IndentListQueryDto, auth: AuthUser): Promise<{ data: IndentSummary[] }> {
    const direction = q.direction ?? 'out';
    if (direction === 'out') this.need(auth, 'supply.indent', 'VIEW');
    else this.need(auth, 'supply.dispatch', 'VIEW');
    // The supplier never sees drafts.
    if (direction === 'in' && q.status === 'DRAFT') return { data: [] };

    const neededBy: Prisma.DateTimeFilter = {};
    const from = dateInput(q.from, 'from');
    const to = dateInput(q.to, 'to');
    if (from) neededBy.gte = from;
    if (to) neededBy.lte = to;
    const where: Prisma.IndentWhereInput = {
      ...(direction === 'out'
        ? { toOutletId: auth.outletId }
        : { fromOutletId: auth.outletId, status: q.status ?? { not: 'DRAFT' as IndentStatus } }),
      ...(direction === 'out' && q.status ? { status: q.status } : {}),
      ...(from || to ? { neededBy } : {}),
    };
    const rows = await this.repo.listIndents(where);
    return { data: await this.summaries(rows) };
  }

  async get(id: string, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.repo.findIndent(id);
    if (!row) throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    const asRequester = row.toOutletId === auth.outletId;
    const asSupplier = row.fromOutletId === auth.outletId;
    if (!asRequester && !asSupplier) throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    if (asSupplier && !asRequester && row.status === 'DRAFT') throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    if (asRequester) this.need(auth, 'supply.indent', 'VIEW');
    else this.need(auth, 'supply.dispatch', 'VIEW');
    return this.detail(row, asSupplier && !asRequester ? 'supplier' : 'requester');
  }

  /** Items below par at the receiving location that the supplier stocks (PLAN 2.5 suggest). */
  /** GET /supply/suppliers: who the current outlet can raise a request to, central kitchens first. */
  async suppliers(auth: AuthUser) {
    const rows = await this.repo.supplierOutlets(auth.outletId);
    const rank = (k: string) => (k === 'CENTRAL_KITCHEN' ? 0 : 1);
    return { data: [...rows].sort((a, b) => rank(a.kind) - rank(b.kind) || a.name.localeCompare(b.name)) };
  }

  async suggest(q: SuggestQueryDto, auth: AuthUser) {
    const { from, requester } = await this.assertParties(q.fromOutletId, auth);
    const location = await this.repo.findLocation(q.toLocationId);
    if (!location || location.outletId !== auth.outletId || !location.isActive) {
      throw apiError(400, 'LOCATION_INVALID', 'Choose a receiving location of this outlet');
    }
    void from;
    const levels = (await this.repo.parLevelsAt(location.id)).filter((l) => l.onHand.lt(l.parLevel));
    const ids = levels.map((l) => l.stockItemId);
    const [stocked, items, cfg] = await Promise.all([
      this.repo.stockedItemIds(q.fromOutletId, ids),
      this.repo.findItems(ids),
      this.config.get(auth.tenantId),
    ]);
    const itemById = new Map(items.map((i) => [i.id, i]));
    const lines = levels
      .map((l) => {
        const item = itemById.get(l.stockItemId);
        if (!item || !item.isActive || !stocked.has(item.id)) return null;
        if (liquorBlocked(item.isLiquor, requester.ownership, cfg.allowLiquorInterOutlet)) return null;
        const qty = suggestFromPar(l.onHand, l.parLevel);
        if (!qty.gt(0)) return null;
        return {
          stockItemId: item.id,
          name: item.name,
          unit: item.baseUnit.toLowerCase(),
          onHand: qty3(l.onHand),
          par: qty3(l.parLevel),
          qty: qty3(qty),
        };
      })
      .filter((l): l is NonNullable<typeof l> => l !== null)
      .sort((a, b) => a.name.localeCompare(b.name));
    return { lines };
  }

  /** The supplier's dispatch board: open indents by needed-by date plus a combined pick list. */
  async board(q: BoardQueryDto, auth: AuthUser): Promise<{ indents: IndentSummary[]; pickList: PickListRow[] }> {
    const date = dateInput(q.date, 'date');
    const rows = await this.repo.boardIndents(auth.outletId, date);
    const indents = await this.summaries(rows);

    const wanted = new Map<string, { qty: Dec; indents: Set<string> }>();
    for (const row of rows) {
      for (const l of row.lines) {
        const qty = l.qtyApproved ?? l.qtyRequested;
        if (!qty.gt(0)) continue;
        const cur = wanted.get(l.stockItemId) ?? { qty: ZERO, indents: new Set<string>() };
        cur.qty = cur.qty.plus(qty);
        cur.indents.add(row.id);
        wanted.set(l.stockItemId, cur);
      }
    }
    const itemIds = [...wanted.keys()];
    const [items, locationIds] = await Promise.all([this.repo.findItems(itemIds), this.repo.activeLocationIds(auth.outletId)]);
    const levels = itemIds.length > 0 ? await this.repo.levelsAt(locationIds, itemIds) : [];
    const onHand = new Map<string, Dec>();
    for (const l of levels) onHand.set(l.stockItemId, (onHand.get(l.stockItemId) ?? ZERO).plus(l.onHand));
    const itemById = new Map(items.map((i) => [i.id, i]));
    const pickList = itemIds
      .map((id): PickListRow | null => {
        const item = itemById.get(id);
        const w = wanted.get(id);
        if (!item || !w) return null;
        return {
          stockItemId: id,
          name: item.name,
          unit: item.baseUnit.toLowerCase(),
          qty: qty3(w.qty),
          onHand: qty3(onHand.get(id) ?? ZERO),
          indents: w.indents.size,
        };
      })
      .filter((r): r is PickListRow => r !== null)
      .sort((a, b) => a.name.localeCompare(b.name));
    return { indents, pickList };
  }

  // ---------------------------------------------------------------------------
  // Requester: create, update, submit, cancel
  // ---------------------------------------------------------------------------

  async create(dto: CreateIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const neededBy = this.neededBy(dto.neededBy);
    const lines = this.normalise(dto.lines);
    const ctx = await this.validateIndent(dto.fromOutletId, dto.toLocationId, lines, auth);

    const id = await this.repo.transaction(async (tx) => {
      const n = await this.docs.next(tx, auth.tenantId, 'IND');
      const created = await this.repo.createIndent(tx, {
        tenantId: auth.tenantId,
        number: nextDocNumber('IND', n),
        fromOutletId: dto.fromOutletId,
        toOutletId: auth.outletId,
        toLocationId: dto.toLocationId,
        status: 'DRAFT',
        neededBy,
        note: dto.note ?? null,
        isFranchise: ctx.requester.ownership === 'FRANCHISE',
        createdById: auth.userId,
        lines: {
          create: lines.map((l) => ({ stockItemId: l.stockItemId, qtyRequested: l.qty, note: l.note })),
        },
      });
      await this.record(tx, auth, 'supply.indent.create', created.id, { number: created.number, lines: lines.length });
      return created.id;
    });
    return this.reload(id, auth);
  }

  async update(id: string, dto: UpdateIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asRequester(id, auth);
    this.expect(row, ['DRAFT']);
    const neededBy = this.neededBy(dto.neededBy);
    const lines = this.normalise(dto.lines);
    const ctx = await this.validateIndent(dto.fromOutletId, dto.toLocationId, lines, auth);

    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['DRAFT'], {
        fromOutletId: dto.fromOutletId,
        toLocationId: dto.toLocationId,
        neededBy,
        note: dto.note ?? null,
        isFranchise: ctx.requester.ownership === 'FRANCHISE',
      });
      if (!ok) throw this.badStatus(row);
      await this.repo.replaceLines(
        tx,
        id,
        lines.map((l) => ({ stockItemId: l.stockItemId, qtyRequested: l.qty, note: l.note })),
      );
      await this.record(tx, auth, 'supply.indent.update', id, { number: row.number, lines: lines.length });
    });
    return this.reload(id, auth);
  }

  async submit(id: string, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asRequester(id, auth);
    this.expect(row, ['DRAFT']);
    if (row.lines.length === 0) throw apiError(400, 'EMPTY_INDENT', 'Add at least one item');
    const lines: NormalLine[] = row.lines.map((l) => ({ stockItemId: l.stockItemId, qty: l.qtyRequested, note: l.note }));
    // The rules are checked again: the supplier, the locations or the liquor setting may have changed since the draft.
    const ctx = await this.validateIndent(row.fromOutletId, row.toLocationId, lines, auth);

    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['DRAFT'], {
        status: 'SUBMITTED',
        submittedAt: new Date(),
        isFranchise: ctx.requester.ownership === 'FRANCHISE',
      });
      if (!ok) throw this.badStatus(row);
      await this.repo.createNotification(tx, {
        tenantId: auth.tenantId,
        outletId: row.fromOutletId,
        permissionKey: 'supply.dispatch',
        type: 'info',
        title: `${ctx.requester.name} requested stock (${row.number})`,
        body: `Needed by ${row.neededBy.toISOString().slice(0, 10)}`,
        data: { indentId: id, number: row.number, kind: 'indent.submitted' },
      });
      await this.record(tx, auth, 'supply.indent.submit', id, { number: row.number });
    });
    this.publishStatus(row, 'SUBMITTED');
    return this.reload(id, auth);
  }

  async cancel(id: string, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asRequester(id, auth);
    this.expect(row, ['DRAFT', 'SUBMITTED', 'ACCEPTED']);
    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['DRAFT', 'SUBMITTED', 'ACCEPTED'], { status: 'CANCELLED' });
      if (!ok) throw this.badStatus(row);
      await this.record(tx, auth, 'supply.indent.cancel', id, { number: row.number, from: row.status });
    });
    this.publishStatus(row, 'CANCELLED');
    return this.reload(id, auth);
  }

  // ---------------------------------------------------------------------------
  // Supplier: accept, reject, dispatch
  // ---------------------------------------------------------------------------

  async accept(id: string, dto: AcceptIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asSupplier(id, auth);
    this.expect(row, ['SUBMITTED']);
    const byId = new Map(row.lines.map((l) => [l.id, l]));
    const approved = new Map<string, Dec>();
    for (const l of dto.lines ?? []) {
      const line = byId.get(l.lineId);
      if (!line) throw apiError(400, 'LINE_NOT_FOUND', 'A line does not belong to this request', { lineId: l.lineId });
      const qty = decimalInput(l.qtyApproved, 'qtyApproved', { dp: 3, min: 0 }) as Dec;
      if (qty.gt(line.qtyRequested)) {
        throw apiError(400, 'QTY_OVER_REQUESTED', 'Approve no more than was requested', { lineId: l.lineId });
      }
      approved.set(l.lineId, qty);
    }

    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['SUBMITTED'], {
        status: 'ACCEPTED',
        acceptedAt: new Date(),
        acceptedById: auth.userId,
      });
      if (!ok) throw this.badStatus(row);
      for (const line of row.lines) {
        await this.repo.updateLine(tx, line.id, { qtyApproved: approved.get(line.id) ?? line.qtyRequested });
      }
      await this.record(tx, auth, 'supply.indent.accept', id, { number: row.number });
    });
    this.publishStatus(row, 'ACCEPTED');
    return this.reload(id, auth);
  }

  async reject(id: string, dto: RejectIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asSupplier(id, auth);
    this.expect(row, ['SUBMITTED']);
    const reason = dto.reason.trim();
    if (!reason) throw invalidField('reason', 'is required');
    const supplier = await this.repo.findOutlet(row.fromOutletId);

    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['SUBMITTED'], { status: 'REJECTED', rejectReason: reason });
      if (!ok) throw this.badStatus(row);
      await this.repo.createNotification(tx, {
        tenantId: auth.tenantId,
        outletId: row.toOutletId,
        permissionKey: 'supply.indent',
        type: 'info',
        title: `${row.number} was rejected by ${supplier?.name ?? 'the supplier'}`,
        body: reason,
        data: { indentId: id, number: row.number, kind: 'indent.rejected' },
      });
      await this.record(tx, auth, 'supply.indent.reject', id, { number: row.number, reason });
    });
    this.publishStatus(row, 'REJECTED');
    return this.reload(id, auth);
  }

  async dispatch(id: string, dto: DispatchIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asSupplier(id, auth);
    this.expect(row, ['ACCEPTED', 'SUBMITTED']);

    const location = await this.repo.findLocation(dto.fromLocationId);
    if (!location || location.outletId !== auth.outletId || !location.isActive) {
      throw apiError(400, 'LOCATION_INVALID', 'Choose a dispatching location of this outlet');
    }
    const [requester, supplier, cfg] = await Promise.all([
      this.repo.findOutlet(row.toOutletId),
      this.repo.findOutlet(row.fromOutletId),
      this.config.get(auth.tenantId),
    ]);
    if (!requester || !supplier) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    const items = await this.repo.findItems(row.lines.map((l) => l.stockItemId));
    const itemById = new Map(items.map((i) => [i.id, i]));
    for (const item of items) {
      if (liquorBlocked(item.isLiquor, requester.ownership, cfg.allowLiquorInterOutlet)) {
        throw apiError(400, 'LIQUOR_TRANSFER_NOT_ALLOWED', 'Liquor cannot be supplied to this outlet', {
          stockItemId: item.id,
          name: item.name,
        });
      }
    }
    if (row.isFranchise && !requester.franchise) {
      throw apiError(409, 'FRANCHISE_AGREEMENT_MISSING', 'The franchise outlet has no agreement to bill against');
    }

    // Per line: what the supplier agreed to (an unaccepted indent is accepted as requested) and what it sends.
    const byId = new Map(row.lines.map((l) => [l.id, l]));
    const sent = new Map<string, Dec>();
    for (const l of dto.lines ?? []) {
      if (!byId.has(l.lineId)) throw apiError(400, 'LINE_NOT_FOUND', 'A line does not belong to this request', { lineId: l.lineId });
      sent.set(l.lineId, decimalInput(l.qty, 'qty', { dp: 3, min: 0 }) as Dec);
    }
    const plan = row.lines.map((l) => {
      const approved = l.qtyApproved ?? l.qtyRequested;
      const qty = sent.get(l.id) ?? approved;
      if (qty.gt(approved)) {
        throw apiError(400, 'QTY_OVER_APPROVED', 'Dispatch no more than was approved', {
          lineId: l.id,
          approved: qty3(approved),
        });
      }
      return { line: l, approved, qty, item: itemById.get(l.stockItemId) as ItemRow };
    });
    if (!plan.some((p) => p.qty.gt(0))) throw apiError(400, 'NOTHING_TO_DISPATCH', 'Dispatch at least one item');

    const now = new Date();
    const ctx = ledgerContext(auth, now);
    const markup = requester.franchise ? requester.franchise.supplyMarkupPercent : ZERO;
    const toState = stateCodeOf(requester);

    await this.repo.transaction(async (tx) => {
      const ok = await this.repo.moveStatus(tx, id, ['ACCEPTED', 'SUBMITTED'], {
        status: 'DISPATCHED',
        fromLocationId: location.id,
        dispatchedAt: now,
        dispatchedById: auth.userId,
        ...(row.status === 'SUBMITTED' ? { acceptedAt: now, acceptedById: auth.userId } : {}),
        ...(dto.note ? { note: row.note ? `${row.note}\n${dto.note}` : dto.note } : {}),
      });
      if (!ok) throw this.badStatus(row);

      const movements: MovementInput[] = [];
      for (const p of plan) {
        if (p.qty.gt(0)) {
          const onHand = await this.ledger.onHand(tx, location.id, p.item.id);
          if (p.qty.gt(onHand)) {
            throw apiError(409, 'INSUFFICIENT_STOCK', `Only ${qty3(onHand)} of ${p.item.name} in ${location.name}`, {
              stockItemId: p.item.id,
              name: p.item.name,
              onHand: qty3(onHand),
            });
          }
          movements.push({
            locationId: location.id,
            stockItemId: p.item.id,
            type: 'TRANSFER_OUT',
            qty: p.qty.neg(),
            refType: 'INDENT',
            refId: id,
          });
        }
        const unitCost = p.item.avgCost;
        let unitPrice = unitCost;
        let gstPercent: Dec | null = null;
        if (row.isFranchise) {
          gstPercent = p.item.supplyGstPercent ?? new Prisma.Decimal(cfg.defaultSupplyGstPercent);
          unitPrice = supplyLine(1, unitCost, markup, gstPercent, cfg.franchisorStateCode, toState).unitPrice;
        }
        await this.repo.updateLine(tx, p.line.id, {
          qtyApproved: p.approved,
          qtyDispatched: p.qty,
          unitCost,
          unitPrice,
          gstPercent,
        });
      }
      await this.ledger.post(tx, ctx, movements);
      await this.hooks?.onIndentDispatched(tx, id);
      await this.repo.createNotification(tx, {
        tenantId: auth.tenantId,
        outletId: row.toOutletId,
        permissionKey: 'supply.indent',
        type: 'info',
        title: `${row.number} was dispatched by ${supplier.name}`,
        data: { indentId: id, number: row.number, kind: 'indent.dispatched' },
      });
      await this.record(tx, auth, 'supply.indent.dispatch', id, {
        number: row.number,
        lines: plan.filter((p) => p.qty.gt(0)).length,
      });
    });
    publishLedgerEvents(this.realtime, ctx.events);
    this.publishStatus(row, 'DISPATCHED');
    return this.reload(id, auth);
  }

  // ---------------------------------------------------------------------------
  // Requester: receive
  // ---------------------------------------------------------------------------

  async receive(id: string, dto: ReceiveIndentDto, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.asRequester(id, auth);
    this.expect(row, ['DISPATCHED']);

    const byId = new Map(row.lines.map((l) => [l.id, l]));
    const given = new Map<string, { qty: Dec; reason: string | null; note: string | null }>();
    for (const l of dto.lines ?? []) {
      if (!byId.has(l.lineId)) throw apiError(400, 'LINE_NOT_FOUND', 'A line does not belong to this request', { lineId: l.lineId });
      given.set(l.lineId, {
        qty: decimalInput(l.qtyReceived, 'qtyReceived', { dp: 3, min: 0 }) as Dec,
        reason: l.shortReason ?? null,
        note: l.note ?? null,
      });
    }
    // A line that is not listed is taken as received in full.
    const plan = row.lines.map((l) => {
      const dispatched = l.qtyDispatched ?? ZERO;
      const g = given.get(l.id);
      const received = g ? g.qty : dispatched;
      if (received.gt(dispatched)) {
        throw apiError(400, 'RECEIVE_MORE_THAN_DISPATCHED', 'You cannot receive more than was dispatched', {
          lineId: l.id,
          dispatched: qty3(dispatched),
        });
      }
      const short = dispatched.minus(received);
      if (short.gt(0) && !g?.reason) {
        throw apiError(400, 'SHORT_REASON_REQUIRED', 'Say why the quantity is short', { lineId: l.id });
      }
      return { line: l, received, reason: short.gt(0) ? g?.reason ?? null : null, note: g?.note ?? null, short };
    });

    const [requester, supplier, cfg] = await Promise.all([
      this.repo.findOutlet(row.toOutletId),
      this.repo.findOutlet(row.fromOutletId),
      this.config.get(auth.tenantId),
    ]);
    if (!requester || !supplier) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');

    let bill = null as ReturnType<typeof billIndent> | null;
    if (row.isFranchise) {
      bill = billIndent(
        plan.map((p) => ({
          qtyReceived: p.received,
          unitPrice: p.line.unitPrice ?? p.line.unitCost ?? ZERO,
          gstPercent: p.line.gstPercent ?? new Prisma.Decimal(cfg.defaultSupplyGstPercent),
        })),
        cfg.franchisorStateCode,
        stateCodeOf(requester),
      );
    }

    const now = new Date();
    const ctx = ledgerContext(auth, now);
    const anyShort = plan.some((p) => p.short.gt(0));

    await this.repo.transaction(async (tx) => {
      const invoiceNo =
        bill && bill.total.gt(0) ? nextDocNumber('SUP', await this.docs.next(tx, auth.tenantId, 'SUP')) : null;
      const ok = await this.repo.moveStatus(tx, id, ['DISPATCHED'], {
        status: 'RECEIVED',
        receivedAt: now,
        receivedById: auth.userId,
        ...(bill
          ? {
              supplyInvoiceNo: invoiceNo,
              subtotal: bill.subtotal,
              cgst: bill.cgst,
              sgst: bill.sgst,
              igst: bill.igst,
              total: bill.total,
            }
          : {}),
      });
      if (!ok) throw this.badStatus(row);

      const movements: MovementInput[] = [];
      for (const p of plan) {
        await this.repo.updateLine(tx, p.line.id, {
          qtyReceived: p.received,
          shortReason: p.reason,
          ...(p.note !== null ? { note: p.note } : {}),
        });
        if (p.received.gt(0)) {
          movements.push({
            locationId: row.toLocationId,
            stockItemId: p.line.stockItemId,
            type: 'TRANSFER_IN',
            qty: p.received,
            // The sender's cost, so the receiving side never moves the average cost.
            unitCost: p.line.unitCost ?? undefined,
            refType: 'INDENT',
            refId: id,
          });
        }
      }
      await this.ledger.post(tx, ctx, movements);
      await this.hooks?.onIndentReceived(tx, id);
      if (anyShort) {
        await this.repo.createNotification(tx, {
          tenantId: auth.tenantId,
          outletId: row.fromOutletId,
          permissionKey: 'supply.dispatch',
          type: 'alert',
          title: `${requester.name} received ${row.number} short`,
          data: { indentId: id, number: row.number, kind: 'indent.short' },
        });
      }
      await this.record(tx, auth, 'supply.indent.receive', id, {
        number: row.number,
        short: anyShort,
        supplyInvoiceNo: invoiceNo,
      });
    });
    publishLedgerEvents(this.realtime, ctx.events);
    this.publishStatus(row, 'RECEIVED');
    return this.reload(id, auth);
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  private need(auth: AuthUser, key: PermissionKey, min: AccessLevel): void {
    if (this.perms.check(auth, key, min)) return;
    throw apiError(403, 'PERMISSION_DENIED', 'You do not have permission to do this', { permission: key, required: min });
  }

  private neededBy(value: string): Date {
    const d = dateInput(value, 'neededBy');
    if (!d) throw invalidField('neededBy', 'is required');
    return d;
  }

  /** Lines with decimals parsed and one row per stock item (duplicates are added up). */
  private normalise(lines: CreateIndentDto['lines']): NormalLine[] {
    if (!lines || lines.length === 0) throw apiError(400, 'EMPTY_INDENT', 'Add at least one item');
    const merged = new Map<string, NormalLine>();
    for (const l of lines) {
      const qty = decimalInput(l.qty, 'qty', { dp: 3, min: 0.001 }) as Dec;
      const cur = merged.get(l.stockItemId);
      if (cur) cur.qty = cur.qty.plus(qty);
      else merged.set(l.stockItemId, { stockItemId: l.stockItemId, qty, note: l.note ?? null });
    }
    return [...merged.values()];
  }

  /** Supplier, locations, items and the liquor rule, for a request made from the caller's outlet. */
  private async validateIndent(fromOutletId: string, toLocationId: string, lines: NormalLine[], auth: AuthUser) {
    const { from, requester } = await this.assertParties(fromOutletId, auth);
    const location = await this.repo.findLocation(toLocationId);
    if (!location || location.outletId !== auth.outletId || !location.isActive) {
      throw apiError(400, 'LOCATION_INVALID', 'Choose a receiving location of this outlet');
    }
    const ids = [...new Set(lines.map((l) => l.stockItemId))];
    const items = await this.repo.findItems(ids);
    if (items.length !== ids.length || items.some((i) => !i.isActive)) {
      throw apiError(400, 'INVALID_REFERENCE', 'A stock item was not found');
    }
    const cfg = await this.config.get(auth.tenantId);
    for (const item of items) {
      if (liquorBlocked(item.isLiquor, requester.ownership, cfg.allowLiquorInterOutlet)) {
        throw apiError(400, 'LIQUOR_TRANSFER_NOT_ALLOWED', 'Liquor cannot be requested by this outlet', {
          stockItemId: item.id,
          name: item.name,
        });
      }
    }
    return { from, requester, location, items };
  }

  /** SUPPLIER_INVALID: the supplier is another active outlet and never a franchise. */
  private async assertParties(fromOutletId: string, auth: AuthUser) {
    const [from, requester] = await Promise.all([this.repo.findOutlet(fromOutletId), this.repo.findOutlet(auth.outletId)]);
    if (!requester) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    if (!from || !from.isActive || from.id === auth.outletId || from.ownership === 'FRANCHISE') {
      throw apiError(400, 'SUPPLIER_INVALID', 'Choose another outlet of the company as the supplier');
    }
    return { from, requester };
  }

  private async asRequester(id: string, auth: AuthUser): Promise<IndentRow> {
    const row = await this.repo.findIndent(id);
    if (!row || (row.toOutletId !== auth.outletId && row.fromOutletId !== auth.outletId)) {
      throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    }
    if (row.toOutletId !== auth.outletId) {
      throw apiError(403, 'INDENT_FORBIDDEN', 'Only the requesting outlet can do this');
    }
    return row;
  }

  private async asSupplier(id: string, auth: AuthUser): Promise<IndentRow> {
    const row = await this.repo.findIndent(id);
    if (!row || (row.toOutletId !== auth.outletId && row.fromOutletId !== auth.outletId)) {
      throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    }
    if (row.fromOutletId !== auth.outletId || row.status === 'DRAFT') {
      throw apiError(403, 'INDENT_FORBIDDEN', 'Only the supplying outlet can do this');
    }
    return row;
  }

  private expect(row: IndentRow, allowed: IndentStatus[]): void {
    if (!allowed.includes(row.status)) throw this.badStatus(row);
  }

  private badStatus(row: IndentRow) {
    return apiError(409, 'INVALID_STATUS', `This request is ${row.status.toLowerCase()}`, { status: row.status });
  }

  private record(tx: Prisma.TransactionClient, auth: AuthUser, action: string, id: string, metadata: Record<string, unknown>) {
    return this.audit.record(tx, {
      tenantId: auth.tenantId,
      actorId: auth.userId,
      action,
      entity: 'Indent',
      entityId: id,
      metadata: { outletId: auth.outletId, ...metadata },
    });
  }

  /** `supply.indent` {id, number, status} to both outlets of the indent, after the commit. */
  private publishStatus(row: IndentRow, status: IndentStatus): void {
    const payload = { id: row.id, number: row.number, status };
    const events: RealtimeEvent[] = [
      outletEvent(row.fromOutletId, 'supply.indent', payload),
      outletEvent(row.toOutletId, 'supply.indent', payload),
    ];
    this.realtime.publish(events);
  }

  private async reload(id: string, auth: AuthUser): Promise<IndentDetail> {
    const row = await this.repo.findIndent(id);
    if (!row) throw apiError(404, 'INDENT_NOT_FOUND', 'Request not found');
    return this.detail(row, row.fromOutletId === auth.outletId ? 'supplier' : 'requester');
  }

  private async lookups(rows: IndentRow[]): Promise<Lookups> {
    const outletIds = [...new Set(rows.flatMap((r) => [r.fromOutletId, r.toOutletId]))];
    const locationIds = [...new Set(rows.flatMap((r) => [r.toLocationId, r.fromLocationId].filter((x): x is string => !!x)))];
    const userIds = [...new Set(rows.map((r) => r.createdById))];
    const [outlets, locations, users] = await Promise.all([
      this.repo.findOutletsByIds(outletIds),
      this.repo.findLocationsByIds(locationIds),
      this.repo.findUsers(userIds),
    ]);
    return {
      outlets: new Map<string, OutletRef>(outlets.map((o) => [o.id, { id: o.id, name: o.name, code: o.code }])),
      locations: new Map(locations.map((l) => [l.id, l.name])),
      users: new Map(users.map((u) => [u.id, userName(u)])),
    };
  }

  private async summaries(rows: IndentRow[]): Promise<IndentSummary[]> {
    if (rows.length === 0) return [];
    const lk = await this.lookups(rows);
    return rows.map((r) => indentSummary(r, lk));
  }

  /** `viewer`: the supplier also sees its own stock; the franchise requester does not see the supplier's cost. */
  private async detail(row: IndentRow, viewer: 'supplier' | 'requester'): Promise<IndentDetail> {
    const lk = await this.lookups([row]);
    const itemIds = row.lines.map((l) => l.stockItemId);
    const items = await this.repo.findItems(itemIds);
    const onHandTo = await this.onHandMap([row.toLocationId], itemIds);
    let onHandFrom: Map<string, Dec> | null = null;
    if (viewer === 'supplier') {
      const locationIds = row.fromLocationId ? [row.fromLocationId] : await this.repo.activeLocationIds(row.fromOutletId);
      onHandFrom = await this.onHandMap(locationIds, itemIds);
    }
    return indentDetail(row, lk, {
      items: new Map(items.map((i) => [i.id, i])),
      onHandFrom,
      onHandTo,
      hideCost: viewer === 'requester' && row.isFranchise,
    });
  }

  private async onHandMap(locationIds: string[], itemIds: string[]): Promise<Map<string, Dec>> {
    const out = new Map<string, Dec>();
    if (locationIds.length === 0 || itemIds.length === 0) return out;
    for (const l of await this.repo.levelsAt(locationIds, itemIds)) {
      out.set(l.stockItemId, (out.get(l.stockItemId) ?? ZERO).plus(l.onHand));
    }
    return out;
  }
}
