import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { bannerFor, EntitlementsView, featureViews } from './entitlement-view';
import { EntitlementService } from './entitlement.service';
import { EntitlementsRepository } from './entitlements.repository';
import { LimitService } from './limit.service';

/** Builds the `GET /entitlements` payload for the caller's tenant and current outlet. */
@Injectable()
export class EntitlementsService {
  constructor(
    private entitlements: EntitlementService,
    private limits: LimitService,
    private repo: EntitlementsRepository,
  ) {}

  async forUser(auth: Pick<AuthUser, 'tenantId' | 'outletId'>): Promise<EntitlementsView> {
    const e = await this.entitlements.forTenant(auth.tenantId);
    const [plans, flags, dueAt] = await Promise.all([
      this.entitlements.publishedPlans(),
      this.entitlements.flagsFor(auth.tenantId),
      e.mode === 'NORMAL' ? Promise.resolve(null) : this.repo.oldestUnpaidDueAt(auth.tenantId),
    ]);
    const limitKeys = Object.keys(e.limits);
    const used = await Promise.all(limitKeys.map((k) => this.limits.used(auth.tenantId, k)));
    const limits: EntitlementsView['limits'] = {};
    limitKeys.forEach((k, i) => {
      limits[k] = { limit: e.limits[k], used: used[i] };
    });
    return {
      status: e.status === 'NONE' ? 'ACTIVE' : e.status,
      mode: e.mode,
      banner: bannerFor(e, dueAt),
      features: featureViews(e, auth.outletId ?? null, plans),
      limits,
      flags,
    };
  }
}
