import { CanActivate, ExecutionContext, Injectable, SetMetadata } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { OutletOwnership } from '@prisma/client';
import { apiError } from '../filters/api-error';
import { IS_PUBLIC_KEY } from '../decorators/public.decorator';
import { OutletScopeRepository } from '../tenancy/outlet-scope.repository';

export const COMPANY_SCOPE_KEY = 'companyScope';

/**
 * Marks a route (or controller) as company-wide: central menu writes, outlet management, head office,
 * franchise statement writes and the company book. A caller whose current outlet is a franchise gets
 * 403 FRANCHISE_SCOPE (PLAN 2.2).
 */
export const CompanyScope = () => SetMetadata(COMPANY_SCOPE_KEY, true);

const CACHE_MS = 60_000;
const cache = new Map<string, { at: number; ownership: OutletOwnership | null }>();

/** Forgets one outlet's cached ownership, or all of them. OutletsService calls this after an update. */
export function clearOutletOwnershipCache(outletId?: string): void {
  if (outletId === undefined) cache.clear();
  else cache.delete(outletId);
}

/**
 * Global guard, registered after PermissionGuard. Only routes with @CompanyScope() are checked. The outlet's
 * ownership is cached for 60 s per outlet.
 */
@Injectable()
export class FranchiseScopeGuard implements CanActivate {
  constructor(
    private reflector: Reflector,
    private repo: OutletScopeRepository,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const targets = [context.getHandler(), context.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(IS_PUBLIC_KEY, targets)) return true;
    if (!this.reflector.getAllAndOverride<boolean>(COMPANY_SCOPE_KEY, targets)) return true;

    const user = context.switchToHttp().getRequest().user as { outletId?: string } | undefined;
    if (!user?.outletId) return true; // unauthenticated callers are the other guards' business

    const ownership = await this.ownershipOf(user.outletId);
    if (ownership === OutletOwnership.FRANCHISE) {
      throw apiError(
        403,
        'FRANCHISE_SCOPE',
        'Signed in at a franchise outlet, you can only work on that outlet.',
      );
    }
    return true;
  }

  private async ownershipOf(outletId: string): Promise<OutletOwnership | null> {
    const hit = cache.get(outletId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.ownership;
    const ownership = await this.repo.ownershipOf(outletId);
    cache.set(outletId, { at: Date.now(), ownership });
    return ownership;
  }
}
