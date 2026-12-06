import { Injectable } from '@nestjs/common';
import type { AuthUser } from '../decorators/current-user.decorator';
import { apiError } from '../filters/api-error';
import { OutletScopeRepository } from './outlet-scope.repository';

export { isCompanyBook } from '../../modules/multi-outlet/multi-outlet-math';

/**
 * Pure part of resolveOutletIds: `requested` narrowed to what the caller can see, in the caller's order. No
 * `requested` (or an empty list) means everything accessible. An empty result is 403 OUTLET_SCOPE: the caller
 * has no outlets at all, or asked only for outlets they cannot see.
 */
export function intersectOutletIds(accessible: string[], requested?: string[] | null): string[] {
  const asked = (requested ?? []).map((id) => id.trim()).filter((id) => id.length > 0);
  const allowed = new Set(accessible);
  const ids = asked.length === 0 ? [...accessible] : [...new Set(asked)].filter((id) => allowed.has(id));
  if (ids.length === 0) {
    throw apiError(403, 'OUTLET_SCOPE', 'You do not have access to those outlets.');
  }
  return ids;
}

/** Head-office outlet scope (PLAN 2.2): the outlets a person may look across. */
@Injectable()
export class OutletScopeService {
  constructor(private repo: OutletScopeRepository) {}

  /** The active outlets where the user has a UserOutlet row. */
  hoScope(auth: Pick<AuthUser, 'userId' | 'tenantId'>): Promise<string[]> {
    return this.repo.accessibleOutletIds(auth.userId, auth.tenantId);
  }

  /** `requested` intersected with hoScope(auth); no `requested` means all of it. Empty gives 403 OUTLET_SCOPE. */
  async resolveOutletIds(auth: Pick<AuthUser, 'userId' | 'tenantId'>, requested?: string[]): Promise<string[]> {
    return intersectOutletIds(await this.hoScope(auth), requested);
  }
}
