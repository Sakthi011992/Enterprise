import { Inject, Injectable, Optional } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';
import { LimitService } from '../entitlements/limit.service';
import { creditsFor } from '../saas/saas-math';
import { AI_PROVIDER, AiProvider, AiRequest, AiResponse } from './provider/ai-provider';

/** The part of S-C's LimitService that this module uses (keys are loosely typed here on purpose). */
export interface LimitPort {
  remaining(tenantId: string, key: string): Promise<number | null>;
  meter(tenantId: string, key: 'ai_credits', n: number): Promise<void>;
}

export interface MeteredResponse extends AiResponse {
  credits: number;
}

/**
 * Every provider call goes through here: `remaining('ai_credits') >= 1` first (402 AI_CREDITS_EXHAUSTED), the call, then
 * `meter('ai_credits', creditsFor(usage))`. The Mock provider costs 1 credit per call. Without a LimitService (unit specs)
 * credits are unlimited and nothing is metered.
 */
@Injectable()
export class AiCreditsService {
  private readonly limits?: LimitPort;

  constructor(
    @Inject(AI_PROVIDER) public readonly provider: AiProvider,
    @Optional() limits?: LimitService,
  ) {
    this.limits = limits as unknown as LimitPort | undefined;
  }

  /** null = unlimited. */
  remaining(tenantId: string): Promise<number | null> {
    return this.limits ? this.limits.remaining(tenantId, 'ai_credits') : Promise.resolve(null);
  }

  /** Remaining count for any limit key (users, ...); null = unlimited or unknown. */
  async remainingFor(tenantId: string, key: string): Promise<number | null> {
    if (!this.limits) return null;
    try {
      return await this.limits.remaining(tenantId, key);
    } catch {
      return null;
    }
  }

  async assertCredits(tenantId: string): Promise<void> {
    const left = await this.remaining(tenantId);
    if (left !== null && left < 1) {
      throw apiError(402, 'AI_CREDITS_EXHAUSTED', 'This month\'s AI credits are used up. Add a credit pack or wait for the next period.');
    }
  }

  async complete(tenantId: string, req: AiRequest): Promise<MeteredResponse> {
    await this.assertCredits(tenantId);
    const res = await this.provider.complete(req);
    const credits = this.provider.kind === 'mock' ? 1 : creditsFor(res.usage.input, res.usage.output);
    if (this.limits) {
      try {
        await this.limits.meter(tenantId, 'ai_credits', credits);
      } catch (err) {
        // The call already happened; the answer is still delivered. The next call is refused by assertCredits.
        if ((err as { getResponse?: () => { code?: string } }).getResponse?.()?.code !== 'AI_CREDITS_EXHAUSTED') throw err;
      }
    }
    return { ...res, credits };
  }
}
