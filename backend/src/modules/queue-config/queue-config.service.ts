import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { UpdateQueueConfigDto } from './dto/queue-config.dto';
import { QueueConfigRepository } from './queue-config.repository';
import { QueueConfigValue, withDefaults } from './queue-config.types';

const CACHE_MS = 5_000;

/**
 * Per-outlet queue configuration (PLAN 2.2). `get(outletId)` is the accessor every other queue
 * service uses; it merges the defaults when the outlet has no row.
 */
@Injectable()
export class QueueConfigService {
  private cache = new Map<string, { at: number; data: QueueConfigValue }>();

  constructor(private repo: QueueConfigRepository) {}

  async get(outletId: string): Promise<QueueConfigValue> {
    const hit = this.cache.get(outletId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;
    const row = await this.repo.find(outletId);
    const data = withDefaults(row?.config);
    this.cache.set(outletId, { at: Date.now(), data });
    return data;
  }

  async update(dto: UpdateQueueConfigDto, auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>): Promise<QueueConfigValue> {
    const next: QueueConfigValue = {
      enabled: dto.enabled,
      paused: dto.paused,
      selfJoin: dto.selfJoin,
      graceMinutes: dto.graceMinutes,
      autoNoShowAfterMinutes: dto.autoNoShowAfterMinutes,
      defaultMinutesPerParty: dto.defaultMinutesPerParty,
      minFillRatio: dto.minFillRatio,
      whatsapp: { enabled: dto.whatsapp.enabled },
      smsFallback: { enabled: dto.smsFallback.enabled },
      defaultLocale: dto.defaultLocale,
      monitor: { languages: [...dto.monitor.languages], promo: [...dto.monitor.promo] },
    };
    if (next.autoNoShowAfterMinutes !== 0 && next.autoNoShowAfterMinutes < next.graceMinutes) {
      throw apiError(
        400,
        'QUEUE_CONFIG_INVALID',
        'Auto no-show must be 0 (off) or at least the grace period',
        { graceMinutes: next.graceMinutes, autoNoShowAfterMinutes: next.autoNoShowAfterMinutes },
      );
    }
    return this.save(next, auth);
  }

  async setPaused(paused: boolean, auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>): Promise<QueueConfigValue> {
    const current = await this.get(auth.outletId);
    return this.save({ ...current, paused }, auth);
  }

  private async save(next: QueueConfigValue, auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>) {
    await this.repo.upsert(auth.tenantId, auth.outletId, next as any, auth.userId ?? null);
    this.cache.delete(auth.outletId);
    return next;
  }
}
