import { createHash, randomUUID } from 'crypto';
import type { NextFunction, Request, Response } from 'express';
import { requestStats } from '../../modules/diagnostics/request-stats';
import { JsonLogger } from './json-logger';
import { metrics } from './metrics';

const REQUEST_ID = /^[A-Za-z0-9._-]{8,64}$/;

export const userHash = (userId: string): string => createHash('sha256').update(userId).digest('hex').slice(0, 12);

/**
 * Express middleware (installed in main.ts before the Nest router): sets `req.requestId` (header `X-Request-Id` when
 * it looks sane, else a new UUID), echoes it back, times the request and writes ONE JSON line when the response is
 * done: `{ level, time, msg, requestId, tenantId, outletId, userHash, method, route, status, durationMs, feature }`.
 * The tenant fields come from `req.user` (filled in by the JWT strategy). Also feeds `http_requests_total`, the
 * duration histogram and the per-tenant request counter used by incident detection.
 */
export function requestLogMiddleware(logger: JsonLogger, now: () => number = Date.now) {
  return (req: Request, res: Response, next: NextFunction): void => {
    const header = req.headers['x-request-id'];
    const incoming = Array.isArray(header) ? header[0] : header;
    const requestId = incoming && REQUEST_ID.test(incoming) ? incoming : randomUUID();
    (req as unknown as { requestId: string }).requestId = requestId;
    res.setHeader('X-Request-Id', requestId);
    const started = now();

    res.on('finish', () => {
      const durationMs = now() - started;
      const r = req as unknown as {
        user?: { tenantId?: string; outletId?: string; userId?: string };
        featureKey?: string;
        route?: { path?: string };
        baseUrl?: string;
      };
      const route = r.route?.path ? `${r.baseUrl ?? ''}${r.route.path}` : 'unmatched';
      const status = res.statusCode;
      const tenantId = r.user?.tenantId;
      metrics.inc('http_requests_total', { route, status });
      metrics.observeDuration(route, durationMs);
      if (tenantId) requestStats.count(tenantId, new Date(now()));
      const level = status >= 500 ? 'error' : status >= 400 ? 'warn' : 'log';
      logger.line(level, 'request', {
        requestId,
        tenantId,
        outletId: r.user?.outletId,
        userHash: r.user?.userId ? userHash(r.user.userId) : undefined,
        method: req.method,
        route,
        status,
        durationMs,
        feature: r.featureKey,
      });
    });
    next();
  };
}
