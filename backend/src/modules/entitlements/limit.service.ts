import { Injectable } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';
import { EntitlementService } from './entitlement.service';
import { EntitlementsRepository } from './entitlements.repository';

/** Keys checked when something is created. */
export type CountedLimitKey = 'users' | 'screens' | 'outlets';
/** Keys metered per calendar month. */
export type MeteredLimitKey = 'whatsapp_messages' | 'ai_credits';

const COUNTED: readonly string[] = ['users', 'screens', 'outlets'];
const METERED: readonly string[] = ['whatsapp_messages', 'ai_credits'];

const LABEL: Record<string, string> = {
  users: 'users',
  screens: 'screens',
  outlets: 'outlets',
  whatsapp_messages: 'WhatsApp messages this month',
  ai_credits: 'AI credits this month',
};

/** Usage period of a date: "2026-12", in IST (the business calendar). */
export function usagePeriod(now: Date): string {
  return new Date(now.getTime() + 330 * 60_000).toISOString().slice(0, 7);
}

/**
 * Plan limits (PLAN 2.5). Counted limits (users, screens, outlets) are checked on create with `assertCanAdd`;
 * monthly limits (WhatsApp messages, AI credits) are metered with `meter`. A null limit is unlimited.
 */
@Injectable()
export class LimitService {
  constructor(
    private entitlements: EntitlementService,
    private repo: EntitlementsRepository,
  ) {}

  /** How much of a limit is used right now. storage_gb is not tracked yet and reads as 0. */
  async used(tenantId: string, key: string): Promise<number> {
    switch (key) {
      case 'users':
        return this.repo.countActiveUsers(tenantId);
      case 'screens':
        return this.repo.countScreens(tenantId);
      case 'outlets':
        return this.repo.countActiveOutlets(tenantId);
      case 'whatsapp_messages':
      case 'ai_credits':
        return this.repo.usedFor(tenantId, key, usagePeriod(this.entitlements.clock()));
      default:
        return 0;
    }
  }

  /**
   * Throws 403 LIMIT_REACHED `{ key, limit, used }` when adding `n` (default 1) would pass the plan limit.
   * Callers for screens must only call it for display/kiosk devices (see SCREEN_DEVICE_TYPES).
   */
  async assertCanAdd(tenantId: string, key: CountedLimitKey, n = 1): Promise<void> {
    if (!COUNTED.includes(key)) return;
    const limit = await this.entitlements.limit(tenantId, key);
    if (limit === null) return;
    const used = await this.used(tenantId, key);
    if (used + n > limit) {
      throw apiError(403, 'LIMIT_REACHED', `Your plan allows ${limit} ${LABEL[key]}. Upgrade to add more.`, { key, limit, used });
    }
  }

  /**
   * Adds `n` to this month's meter. Over the limit it gives the amount back and throws: 402 AI_CREDITS_EXHAUSTED for
   * ai_credits, 403 LIMIT_REACHED (`{ key, limit, used }`) for whatsapp_messages. Unlimited keys just count.
   */
  async meter(tenantId: string, key: MeteredLimitKey, n: number): Promise<void> {
    if (!METERED.includes(key) || n <= 0) return;
    const limit = await this.entitlements.limit(tenantId, key);
    const period = usagePeriod(this.entitlements.clock());
    const total = await this.repo.addUsage(tenantId, key, period, n);
    if (limit === null || total <= limit) return;
    await this.repo.addUsage(tenantId, key, period, -n);
    const used = total - n;
    if (key === 'ai_credits') {
      throw apiError(402, 'AI_CREDITS_EXHAUSTED', 'You have used all AI credits for this month.', { key, limit, used });
    }
    throw apiError(403, 'LIMIT_REACHED', `Your plan allows ${limit} ${LABEL[key]}.`, { key, limit, used });
  }

  /** Gives units back (a metered action that was not carried out after all). Never goes below zero. */
  async refund(tenantId: string, key: MeteredLimitKey, n: number): Promise<void> {
    if (!METERED.includes(key) || n <= 0) return;
    await this.repo.addUsage(tenantId, key, usagePeriod(this.entitlements.clock()), -n);
  }

  /** Units left this period / under the limit; null = unlimited. */
  async remaining(tenantId: string, key: string): Promise<number | null> {
    const limit = await this.entitlements.limit(tenantId, key);
    if (limit === null) return null;
    return Math.max(0, limit - (await this.used(tenantId, key)));
  }
}
