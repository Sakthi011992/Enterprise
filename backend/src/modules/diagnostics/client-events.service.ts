import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import type { DiagSourceName } from '../saas/saas-math';
import { ClientEventsDto } from './dto/diagnostics.dto';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DiagnosticsService } from './diagnostics.service';
import { MAX_CLIENT_EVENTS } from './diagnostics.types';

/** Same in-memory sliding window as the other limited endpoints (single API instance). */
export const CLIENT_EVENTS_LIMIT = { limit: 30, windowMs: 60_000 } as const;

@Injectable()
export class ClientEventsRateLimiter {
  private hits = new Map<string, number[]>();
  now: () => number = Date.now;

  /** Records one call; throws `429 RATE_LIMITED {retryAfter}` over the limit. */
  consume(key: string): void {
    const { limit, windowMs } = CLIENT_EVENTS_LIMIT;
    const t = this.now();
    const list = (this.hits.get(key) ?? []).filter((x) => t - x < windowMs);
    if (list.length >= limit) {
      this.hits.set(key, list);
      throw apiError(429, 'RATE_LIMITED', 'Too many diagnostic batches. Please wait a moment.', {
        retryAfter: Math.max(1, Math.ceil((list[0] + windowMs - t) / 1000)),
      });
    }
    list.push(t);
    this.hits.set(key, list);
    if (this.hits.size > 2000) {
      for (const [k, l] of this.hits) if (!l.length || t - l[l.length - 1] >= windowMs) this.hits.delete(k);
    }
  }
}

/** Source of a client-reported event: payment problems and device/perf signals are routed to their own source. */
export function sourceForClientCode(code: string | undefined): DiagSourceName {
  const c = (code ?? '').toUpperCase();
  if (c.startsWith('PAYMENT')) return 'PAYMENT';
  if (c.startsWith('SLOW_FRAME') || c.startsWith('DEVICE') || c === 'HEARTBEAT' || c === 'OFFLINE_QUEUE') return 'DEVICE';
  return 'CLIENT';
}

/** Receives batches from Flutter devices: heartbeat first, then every event under the tenant's consent. */
@Injectable()
export class ClientEventsService {
  now: () => Date = () => new Date();

  constructor(
    private repo: DiagnosticsRepository,
    private diagnostics: DiagnosticsService,
    private limiter: ClientEventsRateLimiter,
  ) {}

  async ingest(auth: AuthUser, dto: ClientEventsDto): Promise<{ accepted: number }> {
    this.limiter.consume(`${auth.tenantId}:${dto.deviceId ?? auth.userId}`);
    const events = (dto.events ?? []).slice(0, MAX_CLIENT_EVENTS);
    const now = this.now();

    let outletId: string = auth.outletId;
    if (dto.deviceId) {
      const device = await this.repo.findDevice(auth.tenantId, dto.deviceId);
      if (!device) throw apiError(404, 'DEVICE_NOT_FOUND', 'Unknown device');
      outletId = device.outletId;
      await this.repo.updateDevice(device.id, {
        lastSeenAt: now,
        ...(dto.appVersion ? { appVersion: dto.appVersion } : {}),
        ...(dto.mode ? { mode: dto.mode } : {}),
        ...(events.some((e) => e.severity === 'ERROR') ? { lastErrorAt: now } : {}),
      });
    }

    for (const e of events) {
      await this.diagnostics.record({
        tenantId: auth.tenantId,
        outletId,
        deviceId: dto.deviceId ?? null,
        source: sourceForClientCode(e.code),
        severity: e.severity,
        code: e.code ?? null,
        message: e.message,
        flagKeys: e.flagKeys ?? [],
        appVersion: dto.appVersion ?? null,
        durationMs: e.durationMs ?? null,
        context: { ...(e.context ?? {}), ...(e.at ? { clientAt: e.at } : {}), ...(dto.mode ? { mode: dto.mode } : {}) },
      });
    }
    return { accepted: events.length };
  }
}
