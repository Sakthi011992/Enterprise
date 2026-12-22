/**
 * Request rate limits per client address (@nestjs/throttler).
 *
 * Purpose: slow down password and PIN guessing and blunt floods. Two limits:
 * - `default`: every HTTP route. Generous, because a venue's tills, KDS screens
 *   and print agent usually share one public address and poll often.
 *   RATE_LIMIT_PER_MIN, default 3000.
 * - `auth`: only routes marked `@AuthRateLimit()` (sign-in, PIN, password reset,
 *   guest codes, platform sign-in). AUTH_RATE_LIMIT_PER_MIN, default 30.
 *
 * The client address comes from Express `req.ip`, so `TRUST_PROXY` must be set
 * behind a load balancer (see main.ts), or every caller looks the same.
 * Counters are per route and client address, in memory: per server process,
 * reset on restart.
 *
 * Security hardening before selling (Dec 2026).
 */
import { ExecutionContext, Injectable, SetMetadata } from '@nestjs/common';
import { SkipThrottle, ThrottlerGuard, ThrottlerModuleOptions } from '@nestjs/throttler';

const MINUTE_MS = 60_000;

function positiveInt(raw: string | undefined, fallback: number): number {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : fallback;
}

export function rateLimitOptions(env: Record<string, string | undefined> = process.env): ThrottlerModuleOptions {
  return {
    throttlers: [
      { name: 'default', ttl: MINUTE_MS, limit: positiveInt(env.RATE_LIMIT_PER_MIN, 3000) },
      { name: 'auth', ttl: MINUTE_MS, limit: positiveInt(env.AUTH_RATE_LIMIT_PER_MIN, 30) },
    ],
    errorMessage: 'Too many requests. Wait a minute and try again.',
  };
}

/**
 * The `auth` bucket is skipped everywhere except routes marked with this
 * decorator (see `AppThrottlerGuard.handleRequest`).
 */
export const AUTH_RATE_LIMIT = 'security:auth-rate-limit';

export const AuthRateLimit = () => SetMetadata(AUTH_RATE_LIMIT, true);

/** For health checks and similar routes that must never be limited. */
export const NoRateLimit = () => SkipThrottle({ default: true, auth: true });

@Injectable()
export class AppThrottlerGuard extends ThrottlerGuard {
  /** Websocket and other non-HTTP contexts are not limited here. */
  protected async shouldSkip(context: ExecutionContext): Promise<boolean> {
    return context.getType() !== 'http';
  }

  protected async handleRequest(requestProps: Parameters<ThrottlerGuard['handleRequest']>[0]): Promise<boolean> {
    if (requestProps.throttler.name === 'auth') {
      const ctx = requestProps.context;
      const marked = Reflect.getMetadata(AUTH_RATE_LIMIT, ctx.getHandler()) || Reflect.getMetadata(AUTH_RATE_LIMIT, ctx.getClass());
      if (!marked) return true;
    }
    return super.handleRequest(requestProps);
  }

  /** One bucket per client address. */
  protected async getTracker(req: Record<string, any>): Promise<string> {
    return String(req.ip ?? req.socket?.remoteAddress ?? 'unknown');
  }
}
