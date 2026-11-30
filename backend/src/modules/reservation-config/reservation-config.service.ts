import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { UpdateReservationConfigDto } from './dto/reservation-config.dto';
import { ReservationConfigRepository } from './reservation-config.repository';
import { ReservationConfigValue, reservationWithDefaults } from './reservation-config.types';

const CACHE_MS = 5_000;

/**
 * Per-outlet reservation configuration (PLAN 2.2). `get(outletId)` is the accessor other
 * reservation services use; it merges the defaults when the outlet has no row.
 */
@Injectable()
export class ReservationConfigService {
  private cache = new Map<string, { at: number; data: ReservationConfigValue }>();

  constructor(private repo: ReservationConfigRepository) {}

  async get(outletId: string): Promise<ReservationConfigValue> {
    const hit = this.cache.get(outletId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;
    const row = await this.repo.find(outletId);
    const data = reservationWithDefaults(row?.config);
    this.cache.set(outletId, { at: Date.now(), data });
    return data;
  }

  async update(
    dto: UpdateReservationConfigDto,
    auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>,
  ): Promise<ReservationConfigValue> {
    const next: ReservationConfigValue = {
      enabled: dto.enabled,
      onlineBooking: dto.onlineBooking,
      slotMinutes: dto.slotMinutes,
      durationMinutes: dto.durationMinutes,
      holdMinutes: dto.holdMinutes,
      autoNoShowAfterMinutes: dto.autoNoShowAfterMinutes,
      reserveTableBeforeMinutes: dto.reserveTableBeforeMinutes,
      protectForWalkInMinutes: dto.protectForWalkInMinutes,
      openingHours: dto.openingHours.map((h) => ({ day: h.day, open: h.open, close: h.close })),
      lastBookingBeforeCloseMinutes: dto.lastBookingBeforeCloseMinutes,
      maxPartyOnline: dto.maxPartyOnline,
      maxDaysAhead: dto.maxDaysAhead,
      depositFromParty: dto.depositFromParty,
      depositPerPerson: dto.depositPerPerson,
      reminderHoursBefore: dto.reminderHoursBefore,
      freeCancelHoursBefore: dto.freeCancelHoursBefore,
    };
    if (next.autoNoShowAfterMinutes !== 0 && next.autoNoShowAfterMinutes < next.holdMinutes) {
      throw apiError(
        400,
        'RESERVATION_CONFIG_INVALID',
        'Auto no-show must be 0 (off) or at least the hold time',
        { holdMinutes: next.holdMinutes, autoNoShowAfterMinutes: next.autoNoShowAfterMinutes },
      );
    }
    if (new Set(next.openingHours.map((h) => h.day)).size !== next.openingHours.length) {
      throw apiError(400, 'RESERVATION_CONFIG_INVALID', 'Each weekday may appear once in the opening hours', {
        field: 'openingHours',
      });
    }
    if (next.openingHours.some((h) => h.open === h.close)) {
      throw apiError(400, 'RESERVATION_CONFIG_INVALID', 'Opening and closing time must differ', {
        field: 'openingHours',
      });
    }
    await this.repo.upsert(auth.tenantId, auth.outletId, next as any, auth.userId ?? null);
    this.cache.delete(auth.outletId);
    return next;
  }
}
