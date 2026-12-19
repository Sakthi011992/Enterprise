import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { DEFAULT_POS_SETTINGS } from '../menu/menu.service';
import { UpdateOutletSettingsDto } from './dto/outlet-settings.dto';
import { OutletSettingsRepository } from './outlet-settings.repository';

/** Settings for the outlet, with defaults when no row exists yet. */
@Injectable()
export class OutletSettingsService {
  constructor(private repo: OutletSettingsRepository) {}

  async get(auth: AuthUser) {
    const row = await this.repo.find(auth.outletId);
    return {
      outletId: auth.outletId,
      serviceChargePercent: row?.serviceChargePercent ?? new Prisma.Decimal(0),
      serviceChargeTypes: row?.serviceChargeTypes ?? [...DEFAULT_POS_SETTINGS.serviceChargeTypes],
      roundingMode: row?.roundingMode ?? DEFAULT_POS_SETTINGS.roundingMode,
      orderPrefix: row?.orderPrefix ?? 'A',
      invoicePrefix: row?.invoicePrefix ?? 'INV',
      countryCode: row?.countryCode ?? 'IN',
      upiId: row?.upiId ?? null,
      upiPayeeName: row?.upiPayeeName ?? null,
    };
  }

  async update(dto: UpdateOutletSettingsDto, auth: AuthUser) {
    if (dto.countryCode !== undefined && !/^[A-Z]{2}$/.test(dto.countryCode)) {
      throw apiError(400, 'COUNTRY_CODE_INVALID', 'countryCode must be two upper case letters');
    }
    // Invoice prefixes are unique per tenant (each prefix is one gap-free series). Keeping the current prefix is always
    // fine, so tenants whose outlets still share one (older data) can save other settings.
    const current = await this.repo.find(auth.outletId);
    if (dto.invoicePrefix !== (current?.invoicePrefix ?? 'INV')) {
      if (await this.repo.prefixTaken(auth.tenantId, dto.invoicePrefix, auth.outletId)) {
        throw apiError(409, 'INVOICE_PREFIX_TAKEN', 'Another outlet already uses this invoice prefix', {
          invoicePrefix: dto.invoicePrefix,
        });
      }
    }
    const types = [...new Set(dto.serviceChargeTypes)];
    await this.repo.upsert(auth.outletId, {
      serviceChargePercent: new Prisma.Decimal(dto.serviceChargePercent),
      serviceChargeTypes: types,
      roundingMode: dto.roundingMode,
      orderPrefix: dto.orderPrefix,
      invoicePrefix: dto.invoicePrefix,
      ...(dto.countryCode !== undefined ? { countryCode: dto.countryCode } : {}),
      // Left out = keep; null or blank = clear (no QR on the Pay screen).
      ...(dto.upiId !== undefined ? { upiId: dto.upiId?.trim() || null } : {}),
      ...(dto.upiPayeeName !== undefined ? { upiPayeeName: dto.upiPayeeName?.trim() || null } : {}),
    });
    return this.get(auth);
  }
}
