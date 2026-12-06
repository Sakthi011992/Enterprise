import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { UpdateMultiOutletConfigDto } from './dto/multi-outlet-config.dto';
import { MULTI_OUTLET_DEFAULTS, MultiOutletConfigValue } from './multi-outlet-config.types';
import {
  MultiOutletConfigRepository,
  MultiOutletConfigRow,
  MultiOutletConfigWrite,
} from './multi-outlet-config.repository';

const CACHE_MS = 5_000;

export function toConfigValue(row: MultiOutletConfigRow | null): MultiOutletConfigValue {
  if (!row) return { ...MULTI_OUTLET_DEFAULTS };
  return {
    franchisorStateCode: row.franchisorStateCode,
    royaltyGstPercent: row.royaltyGstPercent.toFixed(2),
    defaultSupplyGstPercent: row.defaultSupplyGstPercent.toFixed(2),
    allowLiquorInterOutlet: row.allowLiquorInterOutlet,
  };
}

/**
 * Per-tenant multi-outlet settings (PLAN 2.1). `get(tenantId)` is the accessor the supply and franchise
 * services use; it returns the defaults when the tenant has no row yet.
 */
@Injectable()
export class MultiOutletConfigService {
  private cache = new Map<string, { at: number; data: MultiOutletConfigValue }>();

  constructor(
    private repo: MultiOutletConfigRepository,
    private audit: AuditTrailService,
  ) {}

  async get(tenantId: string): Promise<MultiOutletConfigValue> {
    const hit = this.cache.get(tenantId);
    if (hit && Date.now() - hit.at < CACHE_MS) return { ...hit.data };
    const data = toConfigValue(await this.repo.find(tenantId));
    this.cache.set(tenantId, { at: Date.now(), data });
    return { ...data };
  }

  async update(
    dto: UpdateMultiOutletConfigDto,
    auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>,
  ): Promise<MultiOutletConfigValue> {
    const current = toConfigValue(await this.repo.find(auth.tenantId));
    const next: MultiOutletConfigWrite = {
      franchisorStateCode: dto.franchisorStateCode ?? current.franchisorStateCode,
      royaltyGstPercent: dto.royaltyGstPercent !== undefined ? dto.royaltyGstPercent.toFixed(2) : current.royaltyGstPercent,
      defaultSupplyGstPercent:
        dto.defaultSupplyGstPercent !== undefined ? dto.defaultSupplyGstPercent.toFixed(2) : current.defaultSupplyGstPercent,
      allowLiquorInterOutlet: dto.allowLiquorInterOutlet ?? current.allowLiquorInterOutlet,
    };
    const saved = await this.repo.transaction(async (tx) => {
      const row = await this.repo.upsert(tx, auth.tenantId, next);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId ?? null,
        action: 'multiOutlet.config',
        entity: 'MultiOutletConfig',
        entityId: auth.tenantId,
        metadata: { outletId: auth.outletId, before: current, after: next },
      });
      return row;
    });
    this.cache.delete(auth.tenantId);
    return toConfigValue(saved);
  }
}
