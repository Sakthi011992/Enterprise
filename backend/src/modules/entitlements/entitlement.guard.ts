import { CanActivate, ExecutionContext, Injectable, Logger, NotFoundException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { IS_PUBLIC_KEY } from '../../common/decorators/public.decorator';
import { apiError } from '../../common/filters/api-error';
import { EntitlementService } from './entitlement.service';
import { EntitlementsRepository } from './entitlements.repository';
import {
  classifyPath,
  methodRouteAllows,
  normalizePath,
  publicFeatureFor,
  READ_ONLY_ALLOWED,
  SUSPENDED_ALLOWED,
} from './feature-routes';

const WRITE_METHODS = new Set(['POST', 'PUT', 'PATCH', 'DELETE']);
const PUBLIC_CACHE_MS = 60_000;

interface GuardRequest {
  method?: string;
  url?: string;
  originalUrl?: string;
  route?: { path?: string };
  params?: Record<string, string | undefined>;
  headers?: Record<string, string | string[] | undefined>;
  user?: { tenantId?: string; outletId?: string };
}

/**
 * Global guard (registered after the auth, permission, franchise and roles guards). In order:
 *   1. SKIP routes (auth, subscription, entitlements, platform, support, diagnostics, metrics, health, webhooks): pass.
 *   2. `@Public()` handlers: only the public-feature check (feature off for that tenant: 404), nothing else.
 *   3. Unlisted routes (`unknown`): refused with 403 ROUTE_NOT_CLASSIFIED (fail closed, Dec 2026).
 *      Feature: the route's feature must be in the plan (403 FEATURE_NOT_IN_PLAN `{ feature }`) and on at the caller's
 *      outlet (403 FEATURE_OFF_AT_OUTLET `{ feature }`). Core routes have no feature check.
 *   4. Mode: READ_ONLY refuses writes (402 SUBSCRIPTION_READ_ONLY) except READ_ONLY_ALLOWED; SUSPENDED refuses
 *      everything (402 SUBSCRIPTION_SUSPENDED) except SUSPENDED_ALLOWED.
 * Entitlements come from a 60 s in-memory cache, so a request normally costs no query.
 */
@Injectable()
export class EntitlementGuard implements CanActivate {
  private readonly logger = new Logger('EntitlementGuard');
  private publicCache = new Map<string, { at: number; hit: { tenantId: string; outletId: string } | null }>();

  constructor(
    private reflector: Reflector,
    private entitlements: EntitlementService,
    private repo: EntitlementsRepository,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest<GuardRequest>();
    const path = normalizePath(req.route?.path ?? req.originalUrl ?? req.url ?? '');
    const route = classifyPath(path);
    if (route.kind === 'skip') return true;

    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC_KEY, [context.getHandler(), context.getClass()]);
    if (isPublic) {
      await this.checkPublic(req, path);
      return true;
    }

    const user = req.user;
    if (!user?.tenantId) return true; // not authenticated: the auth guards already decided

    // Fail closed (Dec 2026): a signed-in route that is in no list (skip, core or feature) is refused,
    // so a new controller cannot slip past the plan check. feature-routes.spec.ts keeps every route listed.
    if (route.kind === 'unknown') {
      this.logger.warn(JSON.stringify({ msg: 'entitlements.route_unclassified', path, method: req.method }));
      throw apiError(403, 'ROUTE_NOT_CLASSIFIED', 'This action is not available on your plan.');
    }

    const e = await this.entitlements.forTenant(user.tenantId);
    const outletId = user.outletId ?? null;

    const method = (req.method ?? 'GET').toUpperCase();
    // Data exports are never held back by the plan (D-5): a tenant can always take its data out.
    const isExport = method === 'GET' && methodRouteAllows(SUSPENDED_ALLOWED, method, path);
    if (route.kind === 'feature' && !isExport) {
      const decision = await this.entitlements.check(user.tenantId, outletId, route.feature);
      if (decision === 'NOT_IN_PLAN') {
        throw apiError(403, 'FEATURE_NOT_IN_PLAN', 'This feature is not part of your plan.', { feature: route.feature });
      }
      if (decision === 'OFF_AT_OUTLET') {
        throw apiError(403, 'FEATURE_OFF_AT_OUTLET', 'This feature is turned off at this outlet.', { feature: route.feature });
      }
    }

    if (e.mode === 'SUSPENDED') {
      if (!methodRouteAllows(SUSPENDED_ALLOWED, method, path)) {
        throw apiError(402, 'SUBSCRIPTION_SUSPENDED', 'Your subscription is suspended. Open Subscription to resolve it.', {
          status: e.status,
        });
      }
    } else if (e.mode === 'READ_ONLY') {
      if (WRITE_METHODS.has(method) && !methodRouteAllows(READ_ONLY_ALLOWED, method, path)) {
        throw apiError(402, 'SUBSCRIPTION_READ_ONLY', 'Your subscription is overdue, so the app is read-only.', {
          status: e.status,
        });
      }
    }
    return true;
  }

  /** Public endpoints of a feature answer 404 when the feature is off for the tenant behind the request. */
  private async checkPublic(req: GuardRequest, path: string): Promise<void> {
    const feature = publicFeatureFor(path);
    if (!feature) return;
    const who = await this.resolvePublicTenant(req);
    if (!who) return; // cannot tell whose request this is (e.g. a public token): the handler decides
    const decision = await this.entitlements.check(who.tenantId, who.outletId, feature);
    if (decision !== 'ok') throw new NotFoundException();
  }

  private async resolvePublicTenant(req: GuardRequest): Promise<{ tenantId: string; outletId: string } | null> {
    const params = req.params ?? {};
    if (params.outletCode) return this.cachedLookup(`o:${params.outletCode}`, () => this.repo.outletByCode(params.outletCode as string));
    if (params.qrToken) return this.cachedLookup(`q:${params.qrToken}`, () => this.repo.tableByQrToken(params.qrToken as string));
    const claims = guestClaims(req.headers?.authorization);
    return claims;
  }

  private async cachedLookup(
    key: string,
    load: () => Promise<{ tenantId: string; outletId: string } | null>,
  ): Promise<{ tenantId: string; outletId: string } | null> {
    const now = this.entitlements.clock().getTime();
    const hit = this.publicCache.get(key);
    if (hit && now - hit.at < PUBLIC_CACHE_MS) return hit.hit;
    const found = await load();
    if (this.publicCache.size > 5000) this.publicCache.clear();
    this.publicCache.set(key, { at: now, hit: found });
    return found;
  }
}

/**
 * Reads tenantId/outletId from a guest token WITHOUT verifying it (GuestAuthGuard verifies it later in the same
 * request). Only used to decide whether the feature is on, so a forged claim can at worst turn that one request into a 404.
 */
export function guestClaims(authorization: string | string[] | undefined): { tenantId: string; outletId: string } | null {
  const header = Array.isArray(authorization) ? authorization[0] : authorization;
  if (!header?.startsWith('Bearer ')) return null;
  const parts = header.slice(7).trim().split('.');
  if (parts.length !== 3) return null;
  try {
    const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8')) as { kind?: unknown; tenantId?: unknown; outletId?: unknown };
    if (payload.kind !== 'guest' || typeof payload.tenantId !== 'string' || typeof payload.outletId !== 'string') return null;
    return { tenantId: payload.tenantId, outletId: payload.outletId };
  } catch {
    return null;
  }
}
