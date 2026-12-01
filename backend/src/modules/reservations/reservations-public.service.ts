import { Injectable } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor } from '../../common/pricing/business-date';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { hashToken } from '../auth/token.util';
import { shortName } from '../queue/queue-math';
import { ReservationConfigService } from '../reservation-config/reservation-config.service';
import { PublicAvailabilityQueryDto, PublicBookDto } from './dto/reservations.dto';
import { depositFor } from './reservation-math';
import { addDays, DATE_RE } from './reservation-time';
import { dateLabel, timeLabel } from './reservation-vars';
import { ReservationRateLimiter } from './reservation-rate-limiter';
import { ReservationsRepository } from './reservations.repository';
import { ReservationsService } from './reservations.service';
import { OPEN_STATUSES, ReservationRow } from './reservations.types';

const MAX_ONLINE_ACTIVE_PER_PHONE = 2;
const DAY_MS = 24 * 60 * 60_000;

/**
 * Public guest API (no login): outlet info with slots, online booking, status page and cancel. Outlets are
 * found by `Outlet.code` as system; the tenant context is then set from the outlet (or from the booking).
 */
@Injectable()
export class ReservationsPublicService {
  constructor(
    private repo: ReservationsRepository,
    private config: ReservationConfigService,
    private reservations: ReservationsService,
    private limiter: ReservationRateLimiter,
  ) {}

  /** GET /public/reservations/:outletCode */
  async info(outletCode: string, q: PublicAvailabilityQueryDto, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    const outlet = await this.outletOr404(outletCode);
    const cfg = await this.config.get(outlet.id);
    const areas = await this.repo.listAreas(outlet.id);
    const base = {
      outletName: outlet.name,
      onlineBooking: cfg.enabled && cfg.onlineBooking,
      areas,
      freeCancelHoursBefore: cfg.freeCancelHoursBefore,
      maxPartyOnline: cfg.maxPartyOnline,
      maxDaysAhead: cfg.maxDaysAhead,
    };
    if (!base.onlineBooking) return { ...base, slots: [], depositRequired: 0 };

    const now = new Date();
    const today = businessDateFor(now, outlet.timezone, '05:00');
    const date = q.date ?? today;
    if (!DATE_RE.test(date)) throw apiError(400, 'DATE_INVALID', 'Enter the date as YYYY-MM-DD');
    const partySize = q.partySize ?? 2;
    if (!Number.isInteger(partySize) || partySize < 1) throw apiError(400, 'PARTY_SIZE_INVALID', 'Enter the number of guests');
    if (partySize > cfg.maxPartyOnline) {
      throw apiError(400, 'PARTY_TOO_LARGE', `Online bookings are for up to ${cfg.maxPartyOnline} guests. Please call us for larger groups.`, {
        maxPartyOnline: cfg.maxPartyOnline,
      });
    }
    let areaId: string | null = null;
    if (q.areaId) areaId = (await this.repo.findArea(q.areaId, outlet.id))?.id ?? null;
    const farthest = addDays(today, cfg.maxDaysAhead);
    const { slots } = await this.reservations.computeSlots(outlet.id, date, partySize, areaId, cfg, outlet.timezone);
    return {
      ...base,
      // Slots in the past, or beyond the booking window, are shown as taken. Table names stay private.
      slots: slots.map((s) => ({
        start: s.start.toISOString(),
        available: s.available && s.start.getTime() > now.getTime() && date <= farthest,
      })),
      depositRequired: depositFor(partySize, cfg),
    };
  }

  /** POST /public/reservations/:outletCode */
  async book(outletCode: string, dto: PublicBookDto, ip: string) {
    this.limiter.consume('bookPerIp', ip || 'unknown');
    const outlet = await this.outletOr404(outletCode);
    const cfg = await this.config.get(outlet.id);
    if (!cfg.enabled || !cfg.onlineBooking) {
      throw apiError(403, 'ONLINE_BOOKING_OFF', 'Online booking is not available here. Please call us to book a table.');
    }
    const guestName = this.reservations.cleanName(dto.guestName);
    const phone = this.reservations.cleanPhone(dto.phone);
    if (!phone) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    if (dto.whatsappConsent !== true) {
      throw apiError(400, 'CONSENT_REQUIRED', 'Please agree to receive WhatsApp messages about your booking');
    }
    const partySize = this.reservations.checkParty(dto.partySize, 1000);
    if (partySize > cfg.maxPartyOnline) {
      throw apiError(400, 'PARTY_TOO_LARGE', `Online bookings are for up to ${cfg.maxPartyOnline} guests. Please call us for larger groups.`, {
        maxPartyOnline: cfg.maxPartyOnline,
      });
    }
    const startAt = new Date(dto.startAt);
    if (Number.isNaN(startAt.getTime())) throw apiError(400, 'START_INVALID', 'Enter a valid date and time');
    startAt.setSeconds(0, 0);
    const now = new Date();
    if (startAt.getTime() <= now.getTime() || !this.reservations.onGrid(startAt, cfg, outlet.timezone)) {
      throw apiError(409, 'SLOT_UNAVAILABLE', 'That time is not available');
    }
    const today = businessDateFor(now, outlet.timezone, '05:00');
    if (businessDateFor(startAt, outlet.timezone, '05:00') > addDays(today, cfg.maxDaysAhead)) {
      throw apiError(400, 'TOO_FAR_AHEAD', `Bookings open up to ${cfg.maxDaysAhead} days ahead`, { maxDaysAhead: cfg.maxDaysAhead });
    }
    const areaId = await this.reservations.checkArea(dto.areaId, outlet.id);

    const hash = hashToken(phone);
    if ((await this.repo.countActiveOnlineByPhone(outlet.id, hash, now)) >= MAX_ONLINE_ACTIVE_PER_PHONE) {
      throw apiError(409, 'TOO_MANY_BOOKINGS', `This number already has ${MAX_ONLINE_ACTIVE_PER_PHONE} upcoming online bookings. Please call us to add more.`);
    }
    this.limiter.consume('bookPerPhone', hash);

    const row = await this.reservations.createCore(
      {
        guestName,
        phoneE164: phone,
        whatsappConsent: true,
        partySize,
        startAt,
        areaId,
        tableIds: null,
        occasion: dto.occasion?.trim() || null,
        notes: null,
        status: 'UNCONFIRMED',
        source: 'ONLINE',
        deposit: null, // online payment is out of scope: "payable at the venue"
        requireTables: true,
        createdById: null,
      },
      { tenantId: outlet.tenantId, outletId: outlet.id },
    );
    return { publicToken: row.publicToken, status: row.status, startAt: row.startAt.toISOString(), depositRequired: depositFor(partySize, cfg) };
  }

  /** GET /public/reservations/booking/:publicToken */
  async status(publicToken: string, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    return this.statusShape(await this.rowOr404(publicToken));
  }

  /** POST /public/reservations/booking/:publicToken/cancel. Cancelling twice is fine. */
  async cancel(publicToken: string, ip: string) {
    this.limiter.consume('writePerIp', ip || 'unknown');
    const row = await this.rowOr404(publicToken);
    if (row.status === 'CANCELLED') return this.statusShape(row);
    if (!(OPEN_STATUSES as readonly string[]).includes(row.status)) {
      throw apiError(409, 'RESERVATION_BAD_STATUS', 'This booking can no longer be cancelled', { status: row.status });
    }
    return this.statusShape(await this.reservations.cancelByGuest(row.id));
  }

  // ---------------------------------------------------------------------------

  private async statusShape(row: ReservationRow) {
    const outlet = await this.repo.findOutlet(row.outletId);
    const cfg = await this.config.get(row.outletId);
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const area = row.areaId ? (await this.repo.areasByIds([row.areaId]))[0] : null;
    const deposit = row.depositAmount ? Number(row.depositAmount.toString()) : 0;
    return {
      outletName: outlet?.name ?? '',
      guestName: shortName(row.guestName),
      partySize: row.partySize,
      status: row.status,
      startAt: row.startAt.toISOString(),
      endAt: row.endAt.toISOString(),
      dateLabel: dateLabel(row.startAt, tz),
      timeLabel: timeLabel(row.startAt, tz),
      area: area ? { id: area.id, name: area.name } : null,
      occasion: row.occasion,
      deposit: { status: row.depositStatus, amount: deposit > 0 ? deposit.toFixed(2) : null },
      depositRequired: depositFor(row.partySize, cfg),
      freeCancelHoursBefore: cfg.freeCancelHoursBefore,
      canCancel: (OPEN_STATUSES as readonly string[]).includes(row.status) && row.startAt.getTime() > Date.now() - DAY_MS,
    };
  }

  private async outletOr404(code: string) {
    const outlet = await this.repo.findOutletByCode((code ?? '').trim());
    if (!outlet) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    TenantContext.set({ tenantId: outlet.tenantId, outletId: outlet.id });
    return outlet;
  }

  private async rowOr404(publicToken: string): Promise<ReservationRow> {
    const row = await this.repo.findByPublicToken((publicToken ?? '').trim());
    if (!row) throw apiError(404, 'RESERVATION_NOT_FOUND', 'This booking was not found');
    TenantContext.set({ tenantId: row.tenantId, outletId: row.outletId });
    return row;
  }
}
