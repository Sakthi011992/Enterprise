import { Injectable, OnModuleInit, Optional } from '@nestjs/common';
import { Prisma, QueueEntry, QueueMessageKind, QueueStatus } from '@prisma/client';
import { createHash, randomBytes } from 'crypto';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { OrdersRepository } from '../orders/orders.repository';
import { PrintService } from '../printing/print.service';
import { RealtimeService } from '../realtime/realtime.service';
import { ReservationHooks } from '../reservations/reservation-hooks';
import { outletEvent, RealtimeEvent } from '../realtime/realtime.types';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { QueueConfigValue } from '../queue-config/queue-config.types';
import { QueueMessagingService } from '../queue-messaging/queue-messaging.service';
import { TabsService } from '../tabs/tabs.service';
import {
  CancelQueueEntryDto,
  CreateQueueEntryDto,
  LinkTabDto,
  QueueListQueryDto,
  SeatQueueEntryDto,
  UpdateQueueEntryDto,
} from './dto/queue.dto';
import { CrmHooks } from '../crm/crm-hooks'; // Phase 6 R-B
import { QueueHooks } from './queue-hooks';
import { matchTable, nextSeqFrom, normalisePhone, partyGroup, queueToken } from './queue-math';
import { computeFlow, Flow, quoteFor, Seating, SEATINGS_WINDOW_MS, toEntryView, waitedMinutes } from './queue-view';
import { ACTIVE_STATUSES, isActiveStatus, QueueEntryView, QueueStats } from './queue.types';
import { QueueRepository } from './queue.repository';

const CREATE_ATTEMPTS = 3;
const GRACE_EXTENSION_MS = 5 * 60_000;
const NAME_MAX = 60;

/** True for a unique violation on (outletId, businessDate, token): another party took the same token. */
export function isTokenClash(e: unknown): boolean {
  const err = e as { code?: string; meta?: { target?: unknown } };
  if (err?.code !== 'P2002') return false;
  const target = err.meta?.target;
  return Array.isArray(target) ? target.includes('token') : String(target ?? '').includes('token');
}

export interface QueueSnapshot {
  now: Date;
  cfg: QueueConfigValue;
  active: QueueEntry[];
  seatings: Seating[];
  flow: Map<string, Flow>;
}

export interface NewEntryInput {
  guestName: string;
  phoneE164: string | null;
  partySize: number;
  areaId: string | null;
  notes: string | null;
  whatsappConsent: boolean;
}

interface TransitionSpec {
  from: QueueStatus[];
  data: (e: QueueEntry, now: Date, cfg: QueueConfigValue) => Prisma.QueueEntryUncheckedUpdateInput;
  /** Outgoing WhatsApp (queued only when the entry has a phone and consent). */
  message?: QueueMessageKind;
}

/**
 * Walk-in queue (PLAN 2.4, 2.6): tokens, position and ETA, status transitions, seating, suggestions and the
 * methods Q-C's inbound handler calls (cancelBySystem, extendGrace, statusOf).
 * Mutations run in a transaction; realtime events go out after commit.
 */
@Injectable()
export class QueueService implements OnModuleInit {
  constructor(
    private repo: QueueRepository,
    private config: QueueConfigService,
    private messaging: QueueMessagingService,
    private tabs: TabsService,
    private ordersRepo: OrdersRepository,
    private print: PrintService,
    private realtime: RealtimeService,
    private hooks: QueueHooks,
    // Phase 6 R-B: links a customer profile to a queue entry's phone (optional, no CrmModule import).
    @Optional() private crm?: CrmHooks,
    // Phase 6 R-C: tables booked within `protectForWalkInMinutes` are not offered to walk-ins. No change when absent.
    @Optional() private reservationHooks?: ReservationHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bind((tableId) => this.onTableFreed(tableId));
  }

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /queue. Active entries first (oldest first), then closed (latest first), filtered by status and group. */
  async list(q: QueueListQueryDto, auth: AuthUser): Promise<{ data: QueueEntryView[] }> {
    const now = new Date();
    const cfg = await this.config.get(auth.outletId);
    const date = await this.businessDateOf(auth.outletId, now);
    const all = await this.repo.entriesForDate(auth.outletId, date);
    const snap = await this.snapshotFrom(all, auth.outletId, cfg, now);

    const wanted: Record<string, QueueStatus[]> = {
      active: ACTIVE_STATUSES,
      called: ['CALLED'],
      on_hold: ['ON_HOLD'],
      seated: ['SEATED'],
      closed: ['CANCELLED', 'NO_SHOW'],
    };
    const rows = all.filter(
      (e) => (!q.status || wanted[q.status].includes(e.status)) && (!q.group || partyGroup(e.partySize) === q.group),
    );
    const active = rows.filter((e) => isActiveStatus(e.status));
    const closed = rows
      .filter((e) => !isActiveStatus(e.status))
      .sort((a, b) => (b.closedAt ?? b.createdAt).getTime() - (a.closedAt ?? a.createdAt).getTime());
    return { data: await this.viewsFor([...active, ...closed], snap) };
  }

  /** GET /queue/stats. */
  async stats(auth: AuthUser): Promise<QueueStats> {
    const now = new Date();
    const date = await this.businessDateOf(auth.outletId, now);
    const all = await this.repo.entriesForDate(auth.outletId, date);
    const active = all.filter((e) => isActiveStatus(e.status));
    const seated = all.filter((e) => e.status === 'SEATED' && e.seatedAt);
    const avg = seated.length
      ? seated.reduce((sum, e) => sum + (e.seatedAt!.getTime() - e.createdAt.getTime()), 0) / seated.length / 60_000
      : 0;
    return {
      waiting: active.filter((e) => e.status === 'WAITING' || e.status === 'ON_HOLD').length,
      avgWaitMinutes: Math.round(avg),
      longestWaitMinutes: active.reduce((max, e) => Math.max(max, waitedMinutes(e, now)), 0),
      seatedToday: seated.length,
      noShows: all.filter((e) => e.status === 'NO_SHOW').length,
    };
  }

  /** GET /queue/suggestions: one per FREE active table that has a matching waiting party. */
  async suggestions(auth: AuthUser) {
    const now = new Date();
    const cfg = await this.config.get(auth.outletId);
    const date = await this.businessDateOf(auth.outletId, now);
    const snap = await this.snapshot(auth.outletId, date, cfg, now);
    const waiting = snap.active.filter((e) => e.status === 'WAITING');
    if (!waiting.length) return { data: [] };
    // Phase 6 R-C: skip tables a booking is about to need.
    const protectedIds = (await this.reservationHooks?.protectedTableIds(auth.outletId, now)) ?? new Set<string>();
    const tables = (await this.repo.freeTables(auth.outletId)).filter((t) => !protectedIds.has(t.id));
    const picks: { table: (typeof tables)[number]; entry: QueueEntry }[] = [];
    for (const table of tables) {
      const id = matchTable({ seats: table.seats, areaId: table.areaId }, waiting, cfg.minFillRatio);
      const entry = id ? waiting.find((e) => e.id === id) : undefined;
      if (entry) picks.push({ table, entry });
    }
    const views = await this.viewsFor(
      picks.map((p) => p.entry),
      snap,
    );
    return {
      data: picks.map((p, i) => ({
        table: { id: p.table.id, name: p.table.name, seats: p.table.seats, area: p.table.area },
        entry: views[i],
      })),
    };
  }

  /** GET /queue/:id/messages. */
  async messages(id: string, auth: AuthUser) {
    await this.mustFind(id, auth.outletId);
    return { data: await this.repo.listMessages(id) };
  }

  // ===========================================================================
  // Create and edit
  // ===========================================================================

  /** POST /queue. */
  async create(dto: CreateQueueEntryDto, auth: AuthUser): Promise<QueueEntryView> {
    const cfg = await this.config.get(auth.outletId);
    if (!cfg.enabled) throw apiError(403, 'QUEUE_DISABLED', 'The walk-in queue is turned off for this outlet');

    const guestName = this.cleanName(dto.guestName);
    const phone = this.cleanPhone(dto.phone);
    const consent = dto.whatsappConsent === true;
    if (phone && cfg.whatsapp.enabled && !consent) {
      throw apiError(400, 'CONSENT_REQUIRED', 'Ask the guest to agree to WhatsApp messages, or leave the phone number out');
    }
    const areaId = await this.checkArea(dto.areaId, auth.outletId);

    const { entry } = await this.createEntry(
      {
        guestName,
        phoneE164: consent ? phone : null, // no consent: no phone is stored (paper token)
        partySize: dto.partySize,
        areaId,
        notes: dto.notes?.trim() || null,
        whatsappConsent: consent && !!phone,
      },
      { tenantId: auth.tenantId, outletId: auth.outletId, source: 'HOST', createdById: auth.userId },
    );
    return this.viewOne(entry);
  }

  /**
   * Creates an entry with the next token of the business day. A concurrent create can take the same token:
   * the unique index rejects it, the transaction rolls back and we retry (same as TabsService.open).
   * Shared by the host API and the public join.
   */
  async createEntry(
    input: NewEntryInput,
    ctx: { tenantId: string; outletId: string; source: 'HOST' | 'SELF'; createdById: string | null },
  ): Promise<{ entry: QueueEntry; position: number; etaMinutes: number }> {
    const now = new Date();
    const cfg = await this.config.get(ctx.outletId);
    const outlet = await this.repo.findOutlet(ctx.outletId);
    const date = await this.businessDateOf(ctx.outletId, now);

    const run = async (tx: Prisma.TransactionClient) => {
      const tokens = await this.repo.tokensFor(tx, ctx.outletId, date);
      const token = queueToken(nextSeqFrom(tokens));
      const active = await this.repo.activeEntries(ctx.outletId, date, tx);
      const seatings = await this.repo.recentSeatings(ctx.outletId, new Date(now.getTime() - SEATINGS_WINDOW_MS), tx);
      const quote = quoteFor(input.partySize, active, { now, defaultMinutesPerParty: cfg.defaultMinutesPerParty, seatings });
      const entry = await this.repo.createEntry(tx, {
        tenantId: ctx.tenantId,
        outletId: ctx.outletId,
        businessDate: date,
        token,
        publicToken: randomBytes(16).toString('hex'),
        guestName: input.guestName,
        phoneE164: input.phoneE164,
        phoneHash: input.phoneE164 ? hashPhone(input.phoneE164) : null,
        partySize: input.partySize,
        areaId: input.areaId,
        notes: input.notes,
        whatsappConsent: input.whatsappConsent,
        source: ctx.source,
        status: 'WAITING',
        quotedMinutes: quote.etaMinutes,
        createdById: ctx.createdById,
      });
      await this.notify(tx, entry, 'TOKEN_CREATED', this.vars(entry, outlet?.name ?? '', cfg, quote));
      // Phase 6 R-B: a guest with a stored phone becomes (or is linked to) a customer profile, consent off.
      if (entry.phoneE164) {
        await this.crm?.findOrCreateByPhone(tx, { tenantId: ctx.tenantId, name: entry.guestName, phoneE164: entry.phoneE164, source: 'QUEUE' });
      }
      return { entry, ...quote };
    };

    for (let n = 1; ; n++) {
      try {
        const out = await this.repo.transaction(run);
        this.publish([outletEvent(ctx.outletId, 'queue.updated', { entryId: out.entry.id, status: out.entry.status })]);
        return out;
      } catch (e) {
        if (!isTokenClash(e)) throw e;
        if (n >= CREATE_ATTEMPTS) {
          throw apiError(409, 'QUEUE_TOKEN_CONFLICT', 'Another token was created at the same moment, please try again');
        }
      }
    }
  }

  /** PATCH /queue/:id. Not allowed once the entry is closed. */
  async update(id: string, dto: UpdateQueueEntryDto, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.mustFind(id, auth.outletId);
    if (!isActiveStatus(entry.status)) {
      throw apiError(409, 'QUEUE_ENTRY_CLOSED', 'This entry is closed', { status: entry.status });
    }
    const data: Prisma.QueueEntryUncheckedUpdateInput = {};
    if (dto.guestName !== undefined) data.guestName = this.cleanName(dto.guestName);
    if (dto.partySize !== undefined) data.partySize = dto.partySize;
    if (dto.notes !== undefined) data.notes = dto.notes?.trim() || null;
    if (dto.areaId !== undefined) data.areaId = await this.checkArea(dto.areaId, auth.outletId);
    if (dto.phone !== undefined) {
      const phone = this.cleanPhone(dto.phone);
      if (phone && !entry.whatsappConsent) {
        throw apiError(400, 'CONSENT_REQUIRED', 'This guest did not agree to WhatsApp messages, so no phone number is kept');
      }
      data.phoneE164 = phone;
      data.phoneHash = phone ? hashPhone(phone) : null;
      if (!phone) data.whatsappConsent = false;
    }
    const updated = Object.keys(data).length ? await this.repo.updateEntry(id, data) : entry;
    this.publish([outletEvent(updated.outletId, 'queue.updated', { entryId: id, status: updated.status })]);
    return this.viewOne(updated);
  }

  // ===========================================================================
  // Status transitions
  // ===========================================================================

  /** POST /queue/:id/call. A re-call (already CALLED) bumps callCount and resets the grace period. */
  async call(id: string, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.transit(id, auth.outletId, {
      from: ['WAITING', 'ON_HOLD', 'CALLED'],
      data: (e, now, cfg) => ({
        status: 'CALLED',
        calledAt: now,
        callCount: e.callCount + 1,
        graceUntil: new Date(now.getTime() + cfg.graceMinutes * 60_000),
        graceExtended: false,
        graceAlertedAt: null,
      }),
      message: 'CALLED',
    });
    return this.viewOne(entry);
  }

  /** POST /queue/:id/hold: from WAITING or CALLED. Holding a called party clears the grace period. */
  async hold(id: string, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.transit(id, auth.outletId, {
      from: ['WAITING', 'CALLED'],
      data: () => ({ status: 'ON_HOLD', graceUntil: null, graceExtended: false, graceAlertedAt: null }),
    });
    return this.viewOne(entry);
  }

  /** POST /queue/:id/resume: ON_HOLD to WAITING. */
  async resume(id: string, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.transit(id, auth.outletId, { from: ['ON_HOLD'], data: () => ({ status: 'WAITING' }) });
    return this.viewOne(entry);
  }

  /** POST /queue/:id/no-show. */
  async noShow(id: string, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.transit(id, auth.outletId, this.noShowSpec(ACTIVE_STATUSES));
    return this.viewOne(entry);
  }

  /** POST /queue/:id/cancel. */
  async cancel(id: string, dto: CancelQueueEntryDto, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.transit(id, auth.outletId, this.cancelSpec(dto.reason?.trim() || 'cancelled_by_host', 'CANCELLED'));
    return this.viewOne(entry);
  }

  /**
   * POST /queue/:id/seat. With a linked open tab the tab moves to the table (TabsService.moveToTable claims
   * it); otherwise the table is claimed FREE/RESERVED to OCCUPIED here. No order is opened (D-6).
   */
  async seat(id: string, dto: SeatQueueEntryDto, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.mustFind(id, auth.outletId);
    this.assertFrom(entry, ['WAITING', 'ON_HOLD', 'CALLED']);
    const tab = entry.tabId ? await this.repo.findTab(entry.tabId, auth.outletId) : null;
    const openTab = tab && tab.status === 'OPEN' ? tab : null;
    const now = new Date();
    const seatedData: Prisma.QueueEntryUncheckedUpdateInput = {
      status: 'SEATED',
      tableId: dto.tableId,
      seatedAt: now,
      closedAt: now,
      closedReason: null,
    };

    if (openTab) {
      // moveToTable has its own transaction and claims the table. Errors (TABLE_NOT_FOUND, TABLE_OCCUPIED) pass through.
      await this.tabs.moveToTable(openTab.id, { tableId: dto.tableId }, auth);
      await this.repo.transaction(async (tx) => {
        if ((await this.repo.transition(tx, id, ['WAITING', 'ON_HOLD', 'CALLED'], seatedData)) === 0) {
          throw apiError(409, 'QUEUE_BAD_STATUS', 'This entry changed, please refresh', {});
        }
        await this.ordersRepo.updateOrder(tx, openTab.orderId, { covers: entry.partySize });
      });
    } else {
      await this.repo.transaction(async (tx) => {
        const table = await this.ordersRepo.findTable(tx, dto.tableId, auth.outletId);
        if (!table) throw apiError(404, 'TABLE_NOT_FOUND', 'Table not found');
        const claimed = await this.ordersRepo.claimTable(tx, table.id, auth.outletId, ['FREE', 'RESERVED'], 'OCCUPIED');
        if (claimed === 0) throw apiError(409, 'TABLE_OCCUPIED', `${table.name} is in use`, { tableId: table.id });
        // Losing the race rolls the table claim back with the transaction.
        if ((await this.repo.transition(tx, id, ['WAITING', 'ON_HOLD', 'CALLED'], seatedData)) === 0) {
          throw apiError(409, 'QUEUE_BAD_STATUS', 'This entry changed, please refresh', {});
        }
      });
    }
    const fresh = (await this.repo.findEntry(id))!;
    this.publish([outletEvent(fresh.outletId, 'queue.updated', { entryId: id, status: fresh.status })]);
    return this.viewOne(fresh);
  }

  /** POST /queue/:id/link-tab: an OPEN tab of this outlet that is not on a table and not linked to another party. */
  async linkTab(id: string, dto: LinkTabDto, auth: AuthUser): Promise<QueueEntryView> {
    const entry = await this.mustFind(id, auth.outletId);
    if (!isActiveStatus(entry.status)) {
      throw apiError(409, 'QUEUE_ENTRY_CLOSED', 'This entry is closed', { status: entry.status });
    }
    const tab = await this.repo.findTab(dto.tabId, auth.outletId);
    if (!tab) throw apiError(404, 'TAB_NOT_FOUND', 'Tab not found');
    const other = await this.repo.findActiveByTab(tab.id);
    if (tab.status !== 'OPEN' || tab.tableId || tab.linkType === 'TABLE' || (other && other.id !== entry.id)) {
      throw apiError(409, 'TAB_NOT_LINKABLE', 'This tab cannot be linked: it must be open, not on a table and not used by another token', {
        status: tab.status,
      });
    }
    const updated = await this.repo.updateEntry(id, { tabId: tab.id });
    this.publish([outletEvent(updated.outletId, 'queue.updated', { entryId: id, status: updated.status })]);
    return this.viewOne(updated);
  }

  /** POST /queue/:id/print: paper token on the receipt printer. */
  async printToken(id: string, auth: AuthUser): Promise<{ printJobId: string }> {
    const entry = await this.mustFind(id, auth.outletId);
    const view = await this.viewOne(entry);
    const job = await this.print.queueQueueToken(auth.outletId, {
      token: entry.token,
      guestName: entry.guestName,
      partySize: entry.partySize,
      areaName: view.area?.name || null,
      position: view.position,
      etaMinutes: view.etaMinutes,
    });
    return { printJobId: job.id };
  }

  // ===========================================================================
  // For Q-C (inbound replies), the jobs and the public page. They run in the tenant context already set.
  // ===========================================================================

  /**
   * Guest said CANCEL. Cancels an active entry and queues no message: the caller (QueueInboundService) sends
   * CANCELLED itself. Returns `cancelled: false` when the entry is missing or already closed.
   */
  async cancelBySystem(entryId: string): Promise<{ cancelled: boolean; entry: QueueEntry | null }> {
    const entry = await this.repo.findEntry(entryId);
    if (!entry) return { cancelled: false, entry: null };
    if (!isActiveStatus(entry.status)) return { cancelled: false, entry };
    try {
      const fresh = await this.transit(entryId, undefined, this.cancelSpec('cancelled_by_guest', undefined));
      return { cancelled: true, entry: fresh };
    } catch (e) {
      if ((e as { getStatus?: () => number }).getStatus?.() === 409) return { cancelled: false, entry: await this.repo.findEntry(entryId) };
      throw e;
    }
  }

  /**
   * "5 MIN" reply: extends the grace period by 5 minutes, once, only while CALLED. Queues no message: the
   * caller sends GRACE_EXTENDED or GRACE_REFUSED according to `extended`.
   */
  async extendGrace(entryId: string): Promise<{ extended: boolean; entry: QueueEntry | null }> {
    const entry = await this.repo.findEntry(entryId);
    if (!entry) return { extended: false, entry: null };
    if (entry.status !== 'CALLED' || entry.graceExtended || !entry.graceUntil) return { extended: false, entry };
    const res = await this.repo.extendGrace(entryId, new Date(entry.graceUntil.getTime() + GRACE_EXTENSION_MS));
    const fresh = await this.repo.findEntry(entryId);
    if (res === 0) return { extended: false, entry: fresh };
    this.publish([outletEvent(entry.outletId, 'queue.updated', { entryId, status: 'CALLED' })]);
    return { extended: true, entry: fresh };
  }

  /** Position and ETA for the STATUS reply. Null when the entry does not exist. */
  async statusOf(entryId: string): Promise<{ token: string; position: number | null; etaMinutes: number | null; status: QueueStatus } | null> {
    const entry = await this.repo.findEntry(entryId);
    if (!entry) return null;
    const flow = await this.flowOf(entry);
    return { token: entry.token, position: flow?.position ?? null, etaMinutes: flow?.etaMinutes ?? null, status: entry.status };
  }

  /** Stores the last inbound keyword on the row (the host screen shows `Replied "5 MIN"`) and tells the host screens. */
  async recordReply(entryId: string, lastReply: string): Promise<void> {
    const entry = await this.repo.findEntry(entryId);
    if (!entry) return;
    await this.repo.updateEntry(entryId, { lastReply });
    this.publish([outletEvent(entry.outletId, 'queue.updated', { entryId, status: entry.status })]);
  }

  /** Auto no-show from the job: only a party that is still CALLED. */
  async markNoShowBySystem(entryId: string, now = new Date()): Promise<QueueEntry | null> {
    try {
      return await this.transit(entryId, undefined, this.noShowSpec(['CALLED']), now);
    } catch (e) {
      if ((e as { getStatus?: () => number }).getStatus?.() === 409) return null;
      throw e;
    }
  }

  /**
   * A table became FREE. Publishes `queue.suggestion {tableId, entryId}` when a waiting party matches.
   * Called through QueueHooks after the change has committed.
   */
  async onTableFreed(tableId: string): Promise<void> {
    const table = await this.repo.findTableWithArea(tableId);
    if (!table || table.status !== 'FREE' || table.mergedIntoId) return;
    const cfg = await this.config.get(table.outletId);
    if (!cfg.enabled) return;
    // Phase 6 R-C: a table protected for a booking is not suggested to a walk-in.
    if ((await this.reservationHooks?.protectedTableIds(table.outletId, new Date()))?.has(tableId)) return;
    const date = await this.businessDateOf(table.outletId, new Date());
    const waiting = (await this.repo.activeEntries(table.outletId, date)).filter((e) => e.status === 'WAITING');
    const entryId = matchTable({ seats: table.seats, areaId: table.areaId }, waiting, cfg.minFillRatio);
    if (entryId) this.publish([outletEvent(table.outletId, 'queue.suggestion', { tableId, entryId })]);
  }

  // ===========================================================================
  // Shared pieces (also used by the public, monitor and job services)
  // ===========================================================================

  /** Business date of the outlet as a Date (UTC midnight). */
  async businessDateOf(outletId: string, now: Date): Promise<Date> {
    const outlet = await this.repo.findOutlet(outletId);
    return toDateOnly(businessDateFor(now, outlet?.timezone ?? 'Asia/Kolkata', '05:00'));
  }

  async snapshot(outletId: string, date: Date, cfg: QueueConfigValue, now: Date): Promise<QueueSnapshot> {
    return this.snapshotFrom(await this.repo.entriesForDate(outletId, date), outletId, cfg, now);
  }

  private async snapshotFrom(all: QueueEntry[], outletId: string, cfg: QueueConfigValue, now: Date): Promise<QueueSnapshot> {
    const active = all.filter((e) => isActiveStatus(e.status));
    const seatings = await this.repo.recentSeatings(outletId, new Date(now.getTime() - SEATINGS_WINDOW_MS));
    const flow = computeFlow(active, { now, defaultMinutesPerParty: cfg.defaultMinutesPerParty, seatings });
    return { now, cfg, active, seatings, flow };
  }

  /** Position and ETA of one entry (null once closed). */
  async flowOf(entry: QueueEntry): Promise<Flow | null> {
    if (!isActiveStatus(entry.status)) return null;
    const cfg = await this.config.get(entry.outletId);
    const snap = await this.snapshot(entry.outletId, entry.businessDate, cfg, new Date());
    return snap.flow.get(entry.id) ?? null;
  }

  /** Views for staff, in the order given. Loads areas, tables, tabs and last messages in batches. */
  async viewsFor(entries: QueueEntry[], snap: QueueSnapshot): Promise<QueueEntryView[]> {
    const [areas, tables, tabs, last] = await Promise.all([
      this.repo.areasByIds([...new Set(entries.map((e) => e.areaId).filter((x): x is string => !!x))]),
      this.repo.tablesByIds([...new Set(entries.map((e) => e.tableId).filter((x): x is string => !!x))]),
      this.repo.tabsByIds([...new Set(entries.map((e) => e.tabId).filter((x): x is string => !!x))]),
      this.repo.lastMessages(entries.map((e) => e.id)),
    ]);
    const areaBy = new Map(areas.map((a) => [a.id, a] as const));
    const tableBy = new Map(tables.map((t) => [t.id, t] as const));
    const tabBy = new Map(tabs.map((t) => [t.id, t] as const));
    return entries.map((e) =>
      toEntryView(e, snap.now, {
        area: e.areaId ? areaBy.get(e.areaId) ?? null : null,
        table: e.tableId ? tableBy.get(e.tableId) ?? null : null,
        tab: e.tabId ? tabBy.get(e.tabId) ?? null : null,
        lastMessage: last.get(e.id) ?? null,
        flow: snap.flow.get(e.id) ?? null,
      }),
    );
  }

  /** Staff view of one entry. */
  async viewOne(entry: QueueEntry): Promise<QueueEntryView> {
    const cfg = await this.config.get(entry.outletId);
    const snap = await this.snapshot(entry.outletId, entry.businessDate, cfg, new Date());
    return (await this.viewsFor([entry], snap))[0];
  }

  /** Public cancel from the guest's status page: like a host cancel, and the guest gets a CANCELLED message. */
  async cancelByGuest(entryId: string): Promise<QueueEntry> {
    return this.transit(entryId, undefined, this.cancelSpec('cancelled_by_guest', 'CANCELLED'));
  }

  publish(events: RealtimeEvent[]): void {
    this.realtime.publish(events);
  }

  // ---------------------------------------------------------------------------

  private cancelSpec(reason: string, message: QueueMessageKind | undefined): TransitionSpec {
    return {
      from: ACTIVE_STATUSES,
      data: (_e, now) => ({ status: 'CANCELLED', closedAt: now, closedReason: reason }),
      message,
    };
  }

  private noShowSpec(from: QueueStatus[]): TransitionSpec {
    return {
      from,
      data: (_e, now) => ({ status: 'NO_SHOW', closedAt: now, closedReason: 'no_show' }),
      message: 'NO_SHOW',
    };
  }

  /**
   * One compare-and-set status change plus its outgoing message, in one transaction; `queue.updated` goes
   * out after commit. `outletId` scopes staff calls (undefined for system and guest callers).
   */
  private async transit(id: string, outletId: string | undefined, spec: TransitionSpec, now = new Date()): Promise<QueueEntry> {
    const entry = await this.mustFind(id, outletId);
    this.assertFrom(entry, spec.from);
    const cfg = await this.config.get(entry.outletId);
    const outlet = await this.repo.findOutlet(entry.outletId);
    const flow = spec.message ? await this.flowOf(entry) : null;

    const fresh = await this.repo.transaction(async (tx) => {
      const changed = await this.repo.transition(tx, entry.id, spec.from, spec.data(entry, now, cfg));
      if (changed === 0) throw apiError(409, 'QUEUE_BAD_STATUS', 'This entry changed, please refresh', {});
      const row = (await this.repo.findEntry(entry.id, undefined, tx))!;
      if (spec.message) await this.notify(tx, row, spec.message, this.vars(row, outlet?.name ?? '', cfg, flow));
      return row;
    });
    this.publish([outletEvent(fresh.outletId, 'queue.updated', { entryId: fresh.id, status: fresh.status })]);
    return fresh;
  }

  /** Queues a WhatsApp only for an entry with a phone and consent. Whether WhatsApp is enabled is checked by Q-C. */
  private async notify(tx: Prisma.TransactionClient, entry: QueueEntry, kind: QueueMessageKind, vars: Record<string, string>) {
    if (!entry.phoneE164 || !entry.whatsappConsent) return;
    await this.messaging.enqueue(tx, entry, kind, vars);
  }

  private vars(
    entry: QueueEntry,
    outletName: string,
    cfg: QueueConfigValue,
    flow: { position: number | null; etaMinutes: number | null } | null,
  ): Record<string, string> {
    const base = (process.env.GUEST_APP_BASE_URL ?? 'http://localhost:8080').replace(/\/$/, '');
    return {
      token: entry.token,
      name: entry.guestName,
      position: flow?.position != null ? String(flow.position) : '',
      eta: flow?.etaMinutes != null ? String(flow.etaMinutes) : '',
      outlet: outletName,
      grace: String(cfg.graceMinutes),
      publicToken: entry.publicToken,
      statusUrl: `${base}/q/s/${entry.publicToken}`,
    };
  }

  private async mustFind(id: string, outletId: string | undefined): Promise<QueueEntry> {
    const entry = await this.repo.findEntry(id, outletId);
    if (!entry) throw apiError(404, 'QUEUE_ENTRY_NOT_FOUND', 'Queue entry not found');
    return entry;
  }

  private assertFrom(entry: QueueEntry, from: QueueStatus[]): void {
    if (!from.includes(entry.status)) {
      throw apiError(409, 'QUEUE_BAD_STATUS', `This entry is ${entry.status.toLowerCase().replace('_', ' ')}`, { status: entry.status });
    }
  }

  cleanName(v: string | undefined | null): string {
    const name = (v ?? '').trim().replace(/\s+/g, ' ').slice(0, NAME_MAX);
    if (!name) throw apiError(400, 'GUEST_NAME_REQUIRED', "Enter the guest's name");
    return name;
  }

  cleanPhone(v: string | undefined | null): string | null {
    const raw = (v ?? '').trim();
    if (!raw) return null;
    const phone = normalisePhone(raw);
    if (!phone) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    return phone;
  }

  private async checkArea(areaId: string | null | undefined, outletId: string): Promise<string | null> {
    if (!areaId) return null;
    const area = await this.repo.findArea(areaId, outletId);
    if (!area) throw apiError(404, 'AREA_NOT_FOUND', 'Area not found');
    return area.id;
  }
}

export function hashPhone(e164: string): string {
  return createHash('sha256').update(e164).digest('hex');
}
