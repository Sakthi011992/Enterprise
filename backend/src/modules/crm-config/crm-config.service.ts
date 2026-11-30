import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { CrmConfigRepository } from './crm-config.repository';
import { CrmConfigValue, crmWithDefaults } from './crm-config.types';
import { UpdateCrmConfigDto } from './dto/crm-config.dto';

const CACHE_MS = 5_000;

/**
 * Per-tenant CRM configuration (PLAN 2.2). `get(tenantId)` is the accessor other CRM services use;
 * it merges the defaults when the tenant has no row.
 */
@Injectable()
export class CrmConfigService {
  private cache = new Map<string, { at: number; data: CrmConfigValue }>();

  constructor(private repo: CrmConfigRepository) {}

  async get(tenantId: string): Promise<CrmConfigValue> {
    const hit = this.cache.get(tenantId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;
    const row = await this.repo.find(tenantId);
    const data = crmWithDefaults(row?.config);
    this.cache.set(tenantId, { at: Date.now(), data });
    return data;
  }

  async update(dto: UpdateCrmConfigDto, auth: Pick<AuthUser, 'tenantId' | 'userId'>): Promise<CrmConfigValue> {
    const l = dto.loyalty;
    const next: CrmConfigValue = {
      loyalty: {
        enabled: l.enabled,
        earnPointsPer100: l.earnPointsPer100,
        earnOnLiquor: l.earnOnLiquor,
        pointValue: l.pointValue,
        minRedeemPoints: l.minRedeemPoints,
        maxRedeemPercent: l.maxRedeemPercent,
        tiers: l.tiers.map((t) => ({
          key: t.key,
          name: t.name,
          minLifetimeSpend: t.minLifetimeSpend,
          multiplier: t.multiplier,
        })),
      },
      segments: { lapsedDays: dto.segments.lapsedDays },
    };
    const tiers = next.loyalty.tiers;
    if (tiers[0].minLifetimeSpend !== 0) {
      throw apiError(400, 'CRM_CONFIG_INVALID', 'The first tier must start at 0 lifetime spend', { field: 'tiers' });
    }
    if (new Set(tiers.map((t) => t.key)).size !== tiers.length) {
      throw apiError(400, 'CRM_CONFIG_INVALID', 'Tier keys must be unique', { field: 'tiers' });
    }
    for (let i = 1; i < tiers.length; i++) {
      if (tiers[i].minLifetimeSpend <= tiers[i - 1].minLifetimeSpend) {
        throw apiError(400, 'CRM_CONFIG_INVALID', 'Tiers must be in ascending order of lifetime spend', { field: 'tiers' });
      }
    }
    await this.repo.upsert(auth.tenantId, next as any, auth.userId ?? null);
    this.cache.delete(auth.tenantId);
    return next;
  }
}
