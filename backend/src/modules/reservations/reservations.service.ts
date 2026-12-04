import { Injectable, OnModuleInit, Optional } from '@nestjs/common';
import { Prisma, ReservationStatus } from '@prisma/client';
import { randomBytes } from 'crypto';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor } from '../../common/pricing/business-date';
import { hashToken } from '../auth/token.util';
import { CrmHooks } from '../crm/crm-hooks';
import { ReservationCashHooks } from '../accounting/cash/reservation-cash-hooks'; // Phase 7 A-C
import { OrdersRepository } from '../orders/orders.repository';
import { QueueHooks } from '../queue/queue-hooks';
import { normalisePhone } from '../queue/queue-math';
import { QueueMessagingService } from '../queue-messaging/queue-messaging.service';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent, RealtimeEvent } from '../realtime/realtime.types';
import { ReservationConfigService } from '../reservation-config/reservation-config.service';
import { ReservationConfigValue } from '../reservation-config/reservation-config.types';
import {
  AvailabilityQueryDto,
  CancelReservationDto,
  CreateReservationDto,
  DepositDto,
  ListReservationsQueryDto,
  NoShowReservationDto,
  SeatReservationDto,
  UpdateReservationDto,
} from './dto/reservations.dto';
import { GuestReplyAction, ReservationDepositInput, ReservationHooks } from './reservation-hooks';
import { depositFor, FitTable, fitTables, slotAvailability, SlotAvailability, slotsFor } from './reservation-math';
import { businessDayWindow, DATE_RE, isOnSlotGrid, serviceDayOf } from './reservation-time';
import { money2, toReservationView } from './reservation-view';
import { reservationVars } from './reservation-vars';
import { ReservationsRepository } from './reservations.repository';
import { OPEN_STATUSES, ReservationRow, ReservationView } from './reservations.types';

const NAME_MAX = 60;
const MIN_MS = 60_000;
const DAY_MS = 24 * 60 * MIN_MS;
const VALID_STATUSES: ReservationStatus[] = ['UNCONFIRMED', 'CONFIRMED', 'SEATED', 'COMPLETED', 'CANCELLED', 'NO_SHOW'];

type MessageKind = 'RES_CONFIRMED' | 'RES_REMINDER' | 'RES_CANCELLED' | 'RES_NO_SHOW' | 'RES_CONFIRM_ACK';

/** Input of the shared create (host API and public booking). Already cleaned. */
export interface NewReservationInput {
  guestName: string;
  phoneE164: string | null;
  whatsappConsent: boolean;
  partySize: number;
  startAt: Date;
  areaId: string | null;
  /** Explicit tables, or null to let `fitTables` pick one. */
  tableIds: string[] | null;
  occasion: string | null;
  notes: string | null;
  status: 'CONFIRMED' | 'UNCONFIRMED';
  source: 'HOST' | 'PHONE' | 'ONLINE';
  deposit: { amount: number; method: 'CASH' | 'UPI' | 'CARD'; reference: string | null } | null;
  /** Online bookings need a table; host bookings may be created without one ("needs tables"). */
  requireTables: boolean;
  createdById: string | null;
}

interface TransitionSpec {
  from: ReservationStatus[];
  data: (r: ReservationRow, now: Date) => Prisma.ReservationUncheckedUpdateInput;
  message?: MessageKind;
  /** Give back tables this booking reserved (cancel, no-show). */
  release?: boolean;
}

/**
 * Reservations (PLAN 2.5): booking, availability, status transitions, seating, deposits, walk-in protection and
 * the methods the jobs, the public API and the WhatsApp inbound handler call.
 * Mutations run in a transaction; realtime events go out after commit. Double booking is prevented by locking
 * the involved `dining_tables` rows before re-checking overlaps and inserting.
 */
@Injectable()
export class ReservationsService implements OnModuleInit {
  constructor(
    private repo: ReservationsRepository,
    private config: ReservationConfigService,
    private messaging: QueueMessagingService,
    private ordersRepo: OrdersRepository,
    private realtime: RealtimeService,
    private hooks: ReservationHooks,
    @Optional() private crm?: CrmHooks,
    @Optional() private queueHooks?: QueueHooks,
    // Phase 7 A-C: deposit paid-in (CASH), forfeit and refund accounting. Absent: deposits behave as in Phase 6.
    @Optional() private cashHooks?: ReservationCashHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bind({
      protectedTableIds: (outletId, now) => this.protectedTableIds(outletId, now),
      applyDeposit: (tx, input) => this.applyDeposit(tx, input),
      onOrderPaid: (tx, orderId) => this.onOrderPaid(tx, orderId),
      guestReply: (id, action, lastReply, now) => this.guestReply(id, action, lastReply, now),
    });
  }

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /reservations */
  async list(q: ListReservationsQueryDto, auth: AuthUser): Promise<{ data: ReservationView[] }> {
    const tz = await this.tzOf(auth.outletId);
    let from: string;
    let to: string;
    if (q.from || q.to) {
      from = q.from ?? (q.to as string);
      to = q.to ?? from;
    } else {
      from = to = q.date ?? this.today(tz);
    }
    if (!DATE_RE.test(from) || !DATE_RE.test(to) || to < from) throw apiError(400, 'DATE_INVALID', 'Enter dates as YYYY-MM-DD');
    const window = { from: businessDayWindow(from, tz).from, to: businessDayWindow(to, tz).to };
    const statuses = (q.status ?? '')
      .split(',')
      .map((s) => s.trim().toUpperCase())
      .filter((s): s is ReservationStatus => (VALID_STATUSES as string[]).includes(s));
    const rows = await this.repo.between(auth.outletId, window.from, window.to, statuses);
    return { data: await this.viewsFor(rows, auth.outletId) };
  }

  /** GET /reservations/availability */
  async availability(q: AvailabilityQueryDto, auth: AuthUser) {
    const cfg = await this.config.get(auth.outletId);
    const tz = await this.tzOf(auth.outletId);
    const date = q.date ?? this.today(tz);
    if (!DATE_RE.test(date)) throw apiError(400, 'DATE_INVALID', 'Enter the date as YYYY-MM-DD');
    const partySize = q.partySize ?? 2;
    if (!Number.isInteger(partySize) || partySize < 1 || partySize > 50) {
      throw apiError(400, 'PARTY_SIZE_INVALID', 'Party size must be between 1 and 50');
    }
    const { slots, tables } = await this.computeSlots(auth.outletId, date, partySize, q.areaId ?? null, cfg, tz);
    const byId = new Map(tables.map((t) => [t.id, t] as const));
    return {
      slots: slots.map((s) => ({
        start: s.start.toISOString(),
        available: s.available,
        suggestedTables: s.suggestedTableIds.flatMap((id) => {
          const t = byId.get(id);
          return t ? [{ id: t.id, name: t.name, seats: t.seats }] : [];
        }),
      })),
      depositRequired: depositFor(partySize, cfg),
    };
  }

  /** Slot grid of one service day with the table `fitTables` would pick for each. Shared with the public API. */
  async computeSlots(outletId: string, date: string, partySize: number, areaId: string | null, cfg: ReservationConfigValue, tz: string) {
    const tables = await this.repo.bookableTables(outletId);
    const fit: FitTable[] = tables.map((t) => ({ id: t.id, seats: t.seats, areaId: t.areaId, active: t.isActive }));
    const starts = slotsFor(date, cfg, tz);
    if (!starts.length) return { slots: [] as SlotAvailability[], tables };
    const first = starts[0];
    const end = new Date(starts[starts.length - 1].getTime() + cfg.durationMinutes * MIN_MS);
    const rows = await this.repo.activeOverlapping(outletId, first, end);
    const slices = rows.map((r) => ({ status: r.status, startAt: r.startAt, endAt: r.endAt, tableIds: r.tables.map((t) => t.tableId) }));
    return { slots: slotAvailability(date, partySize, areaId, cfg, fit, slices, tz), tables };
  }

  /** GET /orders/:id/reservation-deposit */
  async depositForOrder(orderId: string, auth: AuthUser) {
    const order = await this.repo.findOrder(orderId);
    if (!order || order.outletId !== auth.outletId || !order.tableId) return { reservationId: null };
    const res = await this.repo.findSeatedWithDeposit(auth.outletId, order.tableId, new Date(Date.now() - DAY_MS));
    if (!res || !res.depositAmount) return { reservationId: null };
    return { reservationId: res.id, amount: money2(res.depositAmount), method: res.depositMethod };
  }

  // ===========================================================================
  // Create and edit
  // ===========================================================================

  /** POST /reservations */
  async create(dto: CreateReservationDto, auth: AuthUser): Promise<ReservationView> {
    const cfg = await this.config.get(auth.outletId);
    if (!cfg.enabled) throw apiError(403, 'RESERVATIONS_DISABLED', 'Reservations are turned off for this outlet');
    const guestName = this.cleanName(dto.guestName);
    const phone = this.cleanPhone(dto.phone);
    const partySize = this.checkParty(dto.partySize, 50);
    const startAt = this.parseStart(dto.startAt);
    const areaId = await this.checkArea(dto.areaId, auth.outletId);
    const tz = await this.tzOf(auth.outletId);
    if (serviceDayOf(startAt, cfg, tz) === null) {
      throw apiError(409, 'SLOT_CLOSED', 'The outlet is not taking bookings at that time');
    }
    const row = await this.createCore(
      {
        guestName,
        phoneE164: phone,
        whatsappConsent: !!phone && dto.whatsappConsent === true,
        partySize,
        startAt,
        areaId,
        tableIds: dto.tableIds?.length ? [...new Set(dto.tableIds)] : null,
        occasion: dto.occasion?.trim() || null,
        notes: dto.notes?.trim() || null,
        status: dto.status ?? 'CONFIRMED',
        source: 'HOST',
        deposit: dto.deposit ? this.cleanDeposit(dto.deposit) : null,
        requireTables: false,
        createdById: auth.userId,
      },
      { tenantId: auth.tenantId, outletId: auth.outletId },
    );
    return this.viewOne(row);
  }

  /**
   * Creates a booking. In one transaction: lock the involved tables, re-check overlaps, insert, link the customer
   * and queue the confirmation. Shared by the host API and the public booking.
   */
  async createCore(input: NewReservationInput, ctx: { tenantId: string; outletId: string }): Promise<ReservationRow> {
    const cfg = await this.config.get(ctx.outletId);
    const outlet = await this.repo.findOutlet(ctx.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const now = new Date();
    const endAt = new Date(input.startAt.getTime() + cfg.durationMinutes * MIN_MS);
    const required = depositFor(input.partySize, cfg);

    const row = await this.repo.transaction(async (tx) => {
      const tables = await this.repo.bookableTables(ctx.outletId, tx);
      const known = new Set(tables.map((t) => t.id));
      if (input.tableIds) {
        const missing = input.tableIds.filter((id) => !known.has(id));
        if (missing.length) throw apiError(404, 'TABLE_NOT_FOUND', 'Table not found', { tableIds: missing });
      }
      // Lock first, then look: a concurrent booking for the same tables waits here and its row is visible below.
      await this.repo.lockTables(tx, input.tableIds ?? tables.map((t) => t.id));
      const overlapping = await this.repo.activeOverlapping(ctx.outletId, input.startAt, endAt, tx);
      const busy = new Set(overlapping.flatMap((r) => r.tables.map((t) => t.tableId)));

      let tableIds: string[];
      if (input.tableIds) {
        const clash = input.tableIds.filter((id) => busy.has(id));
        if (clash.length) throw apiError(409, 'TABLE_CONFLICT', 'A table is already booked at that time', { tableIds: clash });
        tableIds = input.tableIds;
      } else {
        const fit = fitTables(
          input.partySize,
          input.areaId,
          tables.map((t) => ({ id: t.id, seats: t.seats, areaId: t.areaId, active: t.isActive })),
          busy,
        );
        if (!fit && input.requireTables) throw apiError(409, 'SLOT_UNAVAILABLE', 'That time is no longer available');
        tableIds = fit ?? [];
      }

      const customerId = await this.linkCustomer(tx, ctx.tenantId, input.guestName, input.phoneE164);
      const confirmed = input.status === 'CONFIRMED';
      const created = await this.repo.create(
        tx,
        {
          tenantId: ctx.tenantId,
          outletId: ctx.outletId,
          customerId,
          publicToken: randomBytes(16).toString('hex'),
          guestName: input.guestName,
          phoneE164: input.phoneE164,
          phoneHash: input.phoneE164 ? hashToken(input.phoneE164) : null,
          whatsappConsent: input.whatsappConsent,
          partySize: input.partySize,
          startAt: input.startAt,
          endAt,
          areaId: input.areaId,
          occasion: input.occasion,
          notes: input.notes,
          status: input.status,
          source: input.source,
          depositStatus: input.deposit ? 'PAID' : required > 0 ? 'REQUIRED' : 'NONE',
          depositAmount: input.deposit ? input.deposit.amount : required > 0 ? required : null,
          depositMethod: input.deposit ? input.deposit.method : null,
          depositReference: input.deposit?.reference ?? null,
          confirmedAt: confirmed ? now : null,
          createdById: input.createdById,
        },
        tableIds,
      );
      // Phase 7 A-C: a deposit taken with the booking (CASH: paid-in to the drawer).
      if (input.deposit) await this.depositTaken(tx, created, input.deposit, input.createdById);
      if (confirmed) await this.notify(tx, created, 'RES_CONFIRMED', outlet?.name ?? '', tz);
      return created;
    });
    this.publish([this.event(row)]);
    return row;
  }

  /** PATCH /reservations/:id */
  async update(id: string, dto: UpdateReservationDto, auth: AuthUser): Promise<ReservationView> {
    const row = await this.mustFind(id, auth.outletId);
    if (!(OPEN_STATUSES as readonly string[]).includes(row.status)) {
      throw apiError(409, 'RESERVATION_CLOSED', 'This booking is closed', { status: row.status });
    }
    const cfg = await this.config.get(row.outletId);
    const outlet = await this.repo.findOutlet(row.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';

    const data: Prisma.ReservationUncheckedUpdateInput = {};
    if (dto.guestName !== undefined) data.guestName = this.cleanName(dto.guestName);
    if (dto.occasion !== undefined) data.occasion = dto.occasion?.trim() || null;
    if (dto.notes !== undefined) data.notes = dto.notes?.trim() || null;
    if (dto.areaId !== undefined) data.areaId = await this.checkArea(dto.areaId, row.outletId);

    let phone = row.phoneE164;
    const phoneChanged = dto.phone !== undefined;
    if (phoneChanged) {
      phone = this.cleanPhone(dto.phone);
      data.phoneE164 = phone;
      data.phoneHash = phone ? hashToken(phone) : null;
    }
    if (dto.whatsappConsent !== undefined || phoneChanged) {
      data.whatsappConsent = !!phone && (dto.whatsappConsent ?? row.whatsappConsent);
    }

    const partySize = dto.partySize !== undefined ? this.checkParty(dto.partySize, 50) : row.partySize;
    const startAt = dto.startAt !== undefined ? this.parseStart(dto.startAt) : row.startAt;
    const startChanged = startAt.getTime() !== row.startAt.getTime();
    const partyChanged = partySize !== row.partySize;
    if (startChanged && serviceDayOf(startAt, cfg, tz) === null) {
      throw apiError(409, 'SLOT_CLOSED', 'The outlet is not taking bookings at that time');
    }
    const endAt = new Date(startAt.getTime() + cfg.durationMinutes * MIN_MS);
    if (startChanged) {
      Object.assign(data, { startAt, endAt, reminderSentAt: null, holdAlertedAt: null });
    }
    if (partyChanged) data.partySize = partySize;
    if (partyChanged && (row.depositStatus === 'NONE' || row.depositStatus === 'REQUIRED')) {
      const required = depositFor(partySize, cfg);
      data.depositStatus = required > 0 ? 'REQUIRED' : 'NONE';
      data.depositAmount = required > 0 ? required : null;
    }
    const becomesConfirmed = dto.status === 'CONFIRMED' && row.status === 'UNCONFIRMED';
    if (dto.status && dto.status !== row.status) {
      data.status = dto.status;
      if (becomesConfirmed) data.confirmedAt = new Date();
    }

    const explicit = dto.tableIds !== undefined ? [...new Set(dto.tableIds)] : null;
    const recheck = startChanged || partyChanged || explicit !== null;
    const deposit = dto.deposit ? this.cleanDeposit(dto.deposit) : null;
    const hadTables = row.tables.map((t) => t.tableId);

    const fresh = await this.repo.transaction(async (tx) => {
      if (recheck) {
        const tables = await this.repo.bookableTables(row.outletId, tx);
        const known = new Set(tables.map((t) => t.id));
        if (explicit?.length) {
          const missing = explicit.filter((tid) => !known.has(tid));
          if (missing.length) throw apiError(404, 'TABLE_NOT_FOUND', 'Table not found', { tableIds: missing });
        }
        const wanted = explicit !== null ? explicit : hadTables;
        await this.repo.lockTables(tx, wanted.length ? wanted : tables.map((t) => t.id));
        const overlapping = await this.repo.activeOverlapping(row.outletId, startAt, startChanged ? endAt : row.endAt, tx, row.id);
        const busy = new Set(overlapping.flatMap((r) => r.tables.map((t) => t.tableId)));
        let next = wanted;
        if (explicit !== null || hadTables.length) {
          const clash = wanted.filter((tid) => busy.has(tid));
          if (clash.length) throw apiError(409, 'TABLE_CONFLICT', 'A table is already booked at that time', { tableIds: clash });
        } else {
          // Still no table: try to find one for the new time or party.
          const areaId = (data.areaId as string | null | undefined) !== undefined ? (data.areaId as string | null) : row.areaId;
          next =
            fitTables(partySize, areaId, tables.map((t) => ({ id: t.id, seats: t.seats, areaId: t.areaId, active: t.isActive })), busy) ?? [];
        }
        if (explicit !== null || next.length !== hadTables.length) await this.repo.replaceTables(tx, row.id, next);
      }
      if (phoneChanged) data.customerId = await this.linkCustomer(tx, row.tenantId, (data.guestName as string) ?? row.guestName, phone);
      if (deposit) {
        if ((await this.repo.markDepositPaid(tx, row.id, deposit)) === 0) {
          throw apiError(409, 'DEPOSIT_ALREADY_PAID', 'A deposit is already recorded for this booking');
        }
        await this.depositTaken(tx, row, deposit, auth.userId); // Phase 7 A-C
      }
      if (Object.keys(data).length) await this.repo.update(tx, row.id, data);
      const latest = (await this.repo.findById(row.id, undefined, tx)) as ReservationRow;
      if (becomesConfirmed) await this.notify(tx, latest, 'RES_CONFIRMED', outlet?.name ?? '', tz);
      return latest;
    });
    this.publish([this.event(fresh)]);
    return this.viewOne(fresh);
  }

  // ===========================================================================
  // Status transitions
  // ===========================================================================

  /** POST /reservations/:id/confirm */
  async confirm(id: string, auth: AuthUser): Promise<ReservationView> {
    const row = await this.transit(id, auth.outletId, {
      from: ['UNCONFIRMED'],
      data: (_r, now) => ({ status: 'CONFIRMED', confirmedAt: now }),
      // RES_CONFIRMED only when it has not gone out yet (a CONFIRM reply already got RES_CONFIRM_ACK).
      message: (await this.repo.hasOutMessage(id, ['RES_CONFIRMED', 'RES_CONFIRM_ACK'])) ? undefined : 'RES_CONFIRMED',
    });
    return this.viewOne(row);
  }

  /** POST /reservations/:id/complete */
  async complete(id: string, auth: AuthUser): Promise<ReservationView> {
    const row = await this.transit(id, auth.outletId, {
      from: ['SEATED'],
      data: (_r, now) => ({ status: 'COMPLETED', closedAt: now, closedReason: 'completed' }),
    });
    return this.viewOne(row);
  }

  /** POST /reservations/:id/cancel. A PAID deposit stays PAID unless the host says REFUNDED or FORFEITED. */
  async cancel(id: string, dto: CancelReservationDto, auth: AuthUser): Promise<ReservationView> {
    const row = await this.transit(id, auth.outletId, this.cancelSpec(dto.reason?.trim() || 'cancelled_by_host', dto.deposit));
    return this.viewOne(row);
  }

  /** POST /reservations/:id/no-show. A PAID deposit is FORFEITED unless the host says REFUNDED. */
  async noShow(id: string, dto: NoShowReservationDto, auth: AuthUser): Promise<ReservationView> {
    const row = await this.transit(id, auth.outletId, this.noShowSpec(dto.deposit ?? 'FORFEITED'));
    return this.viewOne(row);
  }

  /** From the job: auto no-show. Returns null when somebody else changed the booking first. */
  async markNoShowBySystem(id: string, now = new Date()): Promise<ReservationRow | null> {
    try {
      return await this.transit(id, undefined, this.noShowSpec('FORFEITED'), now);
    } catch (e) {
      if ((e as { getStatus?: () => number }).getStatus?.() === 409) return null;
      throw e;
    }
  }

  /** Guest cancelled (status page): like a host cancel, deposit untouched, guest gets RES_CANCELLED. */
  async cancelByGuest(id: string, now = new Date()): Promise<ReservationRow> {
    return this.transit(id, undefined, this.cancelSpec('cancelled_by_guest', undefined), now);
  }

  /** POST /reservations/:id/seat */
  async seat(id: string, dto: SeatReservationDto, auth: AuthUser): Promise<ReservationView> {
    const row = await this.mustFind(id, auth.outletId);
    this.assertFrom(row, ['UNCONFIRMED', 'CONFIRMED']);
    const explicit = dto.tableIds?.length ? [...new Set(dto.tableIds)] : null;
    const tableIds = explicit ?? row.tables.map((t) => t.tableId);
    if (!tableIds.length) throw apiError(400, 'TABLES_REQUIRED', 'Pick a table to seat this booking');
    const now = new Date();

    await this.repo.transaction(async (tx) => {
      const found = await this.repo.tablesByIds(tableIds, tx);
      const byId = new Map(found.map((t) => [t.id, t] as const));
      for (const tid of tableIds) {
        const t = byId.get(tid);
        if (!t || t.outletId !== row.outletId || !t.isActive) throw apiError(404, 'TABLE_NOT_FOUND', 'Table not found', { tableId: tid });
      }
      for (const tid of [...tableIds].sort()) {
        const claimed = await this.ordersRepo.claimTable(tx, tid, row.outletId, ['FREE', 'RESERVED'], 'OCCUPIED');
        if (claimed === 0) throw apiError(409, 'TABLE_OCCUPIED', `${byId.get(tid)?.name ?? 'The table'} is in use`, { tableId: tid });
      }
      // Losing the race rolls the table claims back with the transaction.
      if ((await this.repo.transition(tx, id, ['UNCONFIRMED', 'CONFIRMED'], { status: 'SEATED', seatedAt: now })) === 0) {
        throw apiError(409, 'RESERVATION_BAD_STATUS', 'This booking changed, please refresh', {});
      }
      if (explicit) await this.repo.replaceTables(tx, id, explicit);
    });
    const fresh = (await this.repo.findById(id)) as ReservationRow;
    this.publish([this.event(fresh)]);
    return this.viewOne(fresh);
  }

  /** POST /reservations/:id/deposit */
  async recordDeposit(id: string, dto: DepositDto, auth: AuthUser): Promise<ReservationView> {
    const row = await this.mustFind(id, auth.outletId);
    if (!['UNCONFIRMED', 'CONFIRMED', 'SEATED'].includes(row.status)) {
      throw apiError(409, 'RESERVATION_CLOSED', 'This booking is closed', { status: row.status });
    }
    const deposit = this.cleanDeposit(dto);
    // Phase 7 A-C: a CASH deposit is a paid-in to the drawer (the Phase 6 gap), via ReservationCashHooks.
    const fresh = await this.repo.transaction(async (tx) => {
      if ((await this.repo.markDepositPaid(tx, id, deposit)) === 0) {
        throw apiError(409, 'DEPOSIT_ALREADY_PAID', 'A deposit is already recorded for this booking');
      }
      await this.depositTaken(tx, row, deposit, auth.userId);
      return (await this.repo.findById(id, undefined, tx)) as ReservationRow;
    });
    this.publish([this.event(fresh)]);
    return this.viewOne(fresh);
  }

  /** POST /reservations/:id/remind: RES_REMINDER now. */
  async remind(id: string, auth: AuthUser): Promise<ReservationView> {
    const row = await this.mustFind(id, auth.outletId);
    this.assertFrom(row, [...OPEN_STATUSES]);
    if (!row.phoneE164 || !row.whatsappConsent) {
      throw apiError(400, 'REMINDER_NOT_POSSIBLE', 'This guest has no phone number or did not agree to WhatsApp messages');
    }
    const fresh = await this.sendReminder(row, new Date());
    return this.viewOne(fresh ?? row);
  }

  /** Queues the reminder and stamps `reminderSentAt` once. Returns null when the reminder was already sent. */
  async sendReminder(row: ReservationRow, now: Date, onlyOnce = false): Promise<ReservationRow | null> {
    const outlet = await this.repo.findOutlet(row.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const fresh = await this.repo.transaction(async (tx) => {
      const won = await this.repo.markReminderSent(tx, row.id, now);
      if (onlyOnce && won === 0) return null;
      await this.notify(tx, row, 'RES_REMINDER', outlet?.name ?? '', tz);
      return (await this.repo.findById(row.id, undefined, tx)) as ReservationRow;
    });
    if (fresh) this.publish([this.event(fresh)]);
    return fresh;
  }

  // ===========================================================================
  // Table holds (used by the jobs)
  // ===========================================================================

  /** FREE tables of the booking become RESERVED. OCCUPIED, CLEANING and others are never touched. */
  async reserveTables(row: ReservationRow): Promise<number> {
    const ids = row.tables.map((t) => t.tableId);
    if (!ids.length) return 0;
    return this.repo.transaction(async (tx) => {
      let n = 0;
      for (const id of [...ids].sort()) n += await this.ordersRepo.claimTable(tx, id, row.outletId, ['FREE'], 'RESERVED');
      return n;
    });
  }

  /**
   * Gives back tables of a closed booking: only when its reserve window had begun (so the job may have reserved
   * them), the table is still RESERVED and no other open booking needs it now.
   */
  private async releaseTables(tx: Prisma.TransactionClient, row: ReservationRow, now: Date, cfg: ReservationConfigValue): Promise<string[]> {
    const ids = row.tables.map((t) => t.tableId);
    if (!ids.length) return [];
    if (now.getTime() < row.startAt.getTime() - cfg.reserveTableBeforeMinutes * MIN_MS) return [];
    const others = await this.repo.openNeedingTables(tx, ids, row.id, now, new Date(now.getTime() + cfg.reserveTableBeforeMinutes * MIN_MS));
    const needed = new Set(others.flatMap((r) => r.tables.map((t) => t.tableId)));
    const freed: string[] = [];
    for (const id of [...ids].sort()) {
      if (needed.has(id)) continue;
      if ((await this.ordersRepo.claimTable(tx, id, row.outletId, ['RESERVED'], 'FREE')) === 1) freed.push(id);
    }
    return freed;
  }

  // ===========================================================================
  // Hooks (bound on init)
  // ===========================================================================

  /** Tables of open bookings starting within `protectForWalkInMinutes`: the queue must not offer them. */
  async protectedTableIds(outletId: string, now: Date): Promise<Set<string>> {
    const cfg = await this.config.get(outletId);
    if (cfg.protectForWalkInMinutes <= 0) return new Set();
    const rows = await this.repo.openStartingBefore(outletId, new Date(now.getTime() + cfg.protectForWalkInMinutes * MIN_MS), now);
    return new Set(rows.flatMap((r) => r.tables.map((t) => t.tableId)));
  }

  /**
   * Inside settle: a payment line with RESERVATION_DEPOSIT_REFERENCE. The booking must be SEATED on the order's
   * table with a PAID deposit of the same method; the amount may not exceed the deposit. Marks it APPLIED.
   * (A smaller amount still uses the whole deposit; the host settles the rest with the guest.)
   */
  async applyDeposit(tx: Prisma.TransactionClient, input: ReservationDepositInput): Promise<void> {
    const order = await this.repo.findOrderTx(tx, input.orderId);
    const res = order?.tableId
      ? await this.repo.findSeatedWithDeposit(input.outletId, order.tableId, new Date(Date.now() - DAY_MS), tx)
      : null;
    if (!res || !res.depositAmount) {
      throw apiError(409, 'RESERVATION_DEPOSIT_UNAVAILABLE', 'No reservation deposit is available for this order');
    }
    if (res.depositMethod !== input.method) {
      throw apiError(400, 'DEPOSIT_METHOD_MISMATCH', `The deposit was taken as ${res.depositMethod}`, { method: res.depositMethod });
    }
    const amount = new Prisma.Decimal(input.amount.toString());
    if (amount.greaterThan(res.depositAmount) || amount.lessThanOrEqualTo(0)) {
      throw apiError(400, 'DEPOSIT_EXCEEDS', `The deposit is only ${money2(res.depositAmount)}`, { deposit: money2(res.depositAmount) });
    }
    if ((await this.repo.markDepositApplied(tx, res.id, input.orderId)) === 0) {
      throw apiError(409, 'DEPOSIT_ALREADY_APPLIED', 'This deposit was already applied');
    }
  }

  /**
   * D-9: a SEATED booking completes when every order on its tables (since it was seated) is settled. Runs in the
   * paid transaction, after the order is PAID. The realtime event goes out straight away (the client refetches).
   */
  async onOrderPaid(tx: Prisma.TransactionClient, orderId: string): Promise<void> {
    const order = await this.repo.findOrderTx(tx, orderId);
    if (!order?.tableId || !order.outletId) return;
    const now = new Date();
    for (const r of await this.repo.seatedOnTable(tx, order.outletId, order.tableId, new Date(now.getTime() - DAY_MS))) {
      const unsettled = await this.repo.countUnsettledOrders(
        tx,
        r.tables.map((t) => t.tableId),
        r.seatedAt ?? r.createdAt,
      );
      if (unsettled > 0) continue;
      const n = await this.repo.transition(tx, r.id, ['SEATED'], { status: 'COMPLETED', closedAt: now, closedReason: 'paid' });
      if (n === 1) this.publish([outletEvent(r.outletId, 'reservation.updated', { reservationId: r.id, status: 'COMPLETED' })]);
    }
  }

  /** Guest reply from WhatsApp (CONFIRM, CANCEL, STATUS): runs in the tenant context set by the inbound handler. */
  async guestReply(id: string, action: GuestReplyAction, lastReply: string, now: Date): Promise<void> {
    const row = await this.repo.findById(id);
    if (!row) return;
    const outlet = await this.repo.findOutlet(row.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const open = (OPEN_STATUSES as readonly string[]).includes(row.status);
    if (open && action === 'CONFIRM') {
      await this.repo.transaction(async (tx) => {
        await this.repo.transition(tx, id, ['UNCONFIRMED'], { status: 'CONFIRMED', confirmedAt: now });
        await this.notify(tx, row, 'RES_CONFIRM_ACK', outlet?.name ?? '', tz);
      });
    } else if (open && action === 'CANCEL') {
      try {
        await this.cancelByGuest(id, now);
      } catch (e) {
        if ((e as { getStatus?: () => number }).getStatus?.() !== 409) throw e;
      }
    } else if (open && action === 'STATUS') {
      // The confirmation text carries the booking details and the status link.
      await this.repo.transaction((tx) => this.notify(tx, row, 'RES_CONFIRMED', outlet?.name ?? '', tz));
    }
    await this.repo.setLastReply(id, lastReply.slice(0, 40));
    const fresh = (await this.repo.findById(id)) ?? row;
    this.publish([this.event(fresh)]);
  }

  // ===========================================================================
  // Shared pieces (also used by the public API and the jobs)
  // ===========================================================================

  /** Views for staff, in the order given. Loads areas, tables and last messages in batches. */
  async viewsFor(rows: ReservationRow[], outletId: string): Promise<ReservationView[]> {
    if (!rows.length) return [];
    const cfg = await this.config.get(outletId);
    const [areas, tables, last] = await Promise.all([
      this.repo.areasByIds([...new Set(rows.map((r) => r.areaId).filter((x): x is string => !!x))]),
      this.repo.tablesByIds([...new Set(rows.flatMap((r) => r.tables.map((t) => t.tableId)))]),
      this.repo.lastMessages(rows.map((r) => r.id)),
    ]);
    const areaBy = new Map(areas.map((a) => [a.id, a] as const));
    const tableList = tables.map((t) => ({ id: t.id, name: t.name, seats: t.seats }));
    const now = new Date();
    return rows.map((r) =>
      toReservationView(r, {
        now,
        area: r.areaId ? areaBy.get(r.areaId) ?? null : null,
        tables: tableList,
        lastMessage: last.get(r.id) ?? null,
        requiredDeposit: depositFor(r.partySize, cfg),
        holdMinutes: cfg.holdMinutes,
      }),
    );
  }

  async viewOne(row: ReservationRow): Promise<ReservationView> {
    return (await this.viewsFor([row], row.outletId))[0];
  }

  publish(events: RealtimeEvent[]): void {
    this.realtime.publish(events);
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

  checkParty(v: number | undefined, max: number): number {
    if (!Number.isInteger(v) || (v as number) < 1 || (v as number) > max) {
      throw apiError(400, 'PARTY_SIZE_INVALID', `Party size must be between 1 and ${max}`);
    }
    return v as number;
  }

  async checkArea(areaId: string | null | undefined, outletId: string): Promise<string | null> {
    if (!areaId) return null;
    const area = await this.repo.findArea(areaId, outletId);
    if (!area) throw apiError(404, 'AREA_NOT_FOUND', 'Area not found');
    return area.id;
  }

  /** Whether `start` is on the slot grid of its service day (online bookings). */
  onGrid(start: Date, cfg: ReservationConfigValue, tz: string): boolean {
    return isOnSlotGrid(start, cfg, tz);
  }

  // ---------------------------------------------------------------------------

  private cancelSpec(reason: string, deposit: 'REFUNDED' | 'FORFEITED' | undefined): TransitionSpec {
    return {
      from: [...OPEN_STATUSES],
      data: (r, now) => ({
        status: 'CANCELLED',
        closedAt: now,
        closedReason: reason,
        ...(deposit && r.depositStatus === 'PAID' ? { depositStatus: deposit } : {}),
      }),
      message: 'RES_CANCELLED',
      release: true,
    };
  }

  private noShowSpec(deposit: 'REFUNDED' | 'FORFEITED'): TransitionSpec {
    return {
      from: [...OPEN_STATUSES],
      data: (r, now) => ({
        status: 'NO_SHOW',
        closedAt: now,
        closedReason: 'no_show',
        ...(r.depositStatus === 'PAID' ? { depositStatus: deposit } : {}),
      }),
      message: 'RES_NO_SHOW',
      release: true,
    };
  }

  /**
   * One compare-and-set status change plus its outgoing message and table release, in one transaction;
   * `reservation.updated` goes out after commit. `outletId` scopes staff calls (undefined for system and guests).
   */
  private async transit(id: string, outletId: string | undefined, spec: TransitionSpec, now = new Date()): Promise<ReservationRow> {
    const row = await this.mustFind(id, outletId);
    this.assertFrom(row, spec.from);
    const cfg = await this.config.get(row.outletId);
    const outlet = await this.repo.findOutlet(row.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    let freed: string[] = [];
    const depositWasPaid = row.depositStatus === 'PAID'; // Phase 7 A-C: read before the transition changes it
    const fresh = await this.repo.transaction(async (tx) => {
      if ((await this.repo.transition(tx, row.id, spec.from, spec.data(row, now))) === 0) {
        throw apiError(409, 'RESERVATION_BAD_STATUS', 'This booking changed, please refresh', {});
      }
      const updated = (await this.repo.findById(row.id, undefined, tx)) as ReservationRow;
      // Phase 7 A-C: a PAID deposit that this transition forfeited or refunded leaves the customer-deposit liability.
      if (depositWasPaid && (updated.depositStatus === 'FORFEITED' || updated.depositStatus === 'REFUNDED')) {
        await this.depositReleased(tx, updated, updated.depositStatus);
      }
      if (spec.release) freed = await this.releaseTables(tx, updated, now, cfg);
      if (spec.message) await this.notify(tx, updated, spec.message, outlet?.name ?? '', tz);
      return updated;
    });
    this.publish([this.event(fresh)]);
    for (const t of freed) this.queueHooks?.tableFreed(t); // walk-in queue match suggestion
    return fresh;
  }

  /** Queues a WhatsApp only for a booking with a phone and consent; enqueueReservation checks the rest. */
  private async notify(tx: Prisma.TransactionClient, row: ReservationRow, kind: MessageKind, outletName: string, tz: string) {
    if (!row.phoneE164 || !row.whatsappConsent) return;
    await this.messaging.enqueueReservation(tx, row, kind, reservationVars(row, outletName, tz));
  }

  /** Customer profile for the phone (service relationship: consent stays off). Null without CrmHooks or a phone. */
  private async linkCustomer(tx: Prisma.TransactionClient, tenantId: string, name: string, phoneE164: string | null): Promise<string | null> {
    if (!this.crm || !phoneE164) return null;
    const c: unknown = await this.crm.findOrCreateByPhone(tx, { tenantId, name, phoneE164, source: 'RESERVATION' });
    if (typeof c === 'string') return c;
    return (c as { id?: string } | null)?.id ?? null;
  }

  /** Phase 7 A-C: tells accounting a deposit was recorded as PAID (inside the caller's transaction). */
  private async depositTaken(
    tx: Prisma.TransactionClient,
    row: ReservationRow,
    deposit: { amount: number; method: 'CASH' | 'UPI' | 'CARD' },
    userId: string | null,
  ): Promise<void> {
    await this.cashHooks?.depositReceived(tx, {
      tenantId: row.tenantId,
      outletId: row.outletId,
      reservationId: row.id,
      guestName: row.guestName,
      amount: deposit.amount,
      method: deposit.method,
      userId,
    });
  }

  /** Phase 7 A-C: a PAID deposit became FORFEITED (Dr customer deposits / Cr other sales) or REFUNDED. */
  private async depositReleased(tx: Prisma.TransactionClient, row: ReservationRow, outcome: 'FORFEITED' | 'REFUNDED'): Promise<void> {
    if (!row.depositAmount || !row.depositMethod) return;
    await this.cashHooks?.depositReleased(tx, {
      tenantId: row.tenantId,
      outletId: row.outletId,
      reservationId: row.id,
      guestName: row.guestName,
      amount: row.depositAmount,
      method: row.depositMethod,
      userId: null,
      outcome,
    });
  }

  private cleanDeposit(d: DepositDto): { amount: number; method: 'CASH' | 'UPI' | 'CARD'; reference: string | null } {
    if (!(d.amount > 0)) throw apiError(400, 'DEPOSIT_INVALID', 'Enter the deposit amount');
    return { amount: Math.round(d.amount * 100) / 100, method: d.method, reference: d.reference?.trim() || null };
  }

  private parseStart(v: string | undefined): Date {
    const d = new Date(v ?? '');
    if (Number.isNaN(d.getTime())) throw apiError(400, 'START_INVALID', 'Enter a valid date and time');
    d.setSeconds(0, 0);
    return d;
  }

  private event(r: ReservationRow): RealtimeEvent {
    return outletEvent(r.outletId, 'reservation.updated', { reservationId: r.id, status: r.status });
  }

  private async tzOf(outletId: string): Promise<string> {
    return (await this.repo.findOutlet(outletId))?.timezone ?? 'Asia/Kolkata';
  }

  private today(tz: string): string {
    return businessDateFor(new Date(), tz, '05:00');
  }

  private async mustFind(id: string, outletId: string | undefined): Promise<ReservationRow> {
    const row = await this.repo.findById(id, outletId);
    if (!row) throw apiError(404, 'RESERVATION_NOT_FOUND', 'Reservation not found');
    return row;
  }

  private assertFrom(row: ReservationRow, from: readonly string[]): void {
    if (!from.includes(row.status)) {
      throw apiError(409, 'RESERVATION_BAD_STATUS', `This booking is ${row.status.toLowerCase().replace('_', ' ')}`, { status: row.status });
    }
  }
}
