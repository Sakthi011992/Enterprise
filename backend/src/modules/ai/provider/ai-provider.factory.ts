import { apiError } from '../../../common/filters/api-error';
import { AiProvider, AiResponse } from './ai-provider';
import { AnthropicProvider, FetchLike } from './anthropic.provider';
import { MockAiProvider } from './mock.provider';

type Env = Record<string, string | undefined>;

/** Stands in when AI_PROVIDER=anthropic but there is no key: the app boots, AI routes answer 503. */
export class UnconfiguredAiProvider implements AiProvider {
  readonly kind = 'unconfigured' as const;
  complete(): Promise<AiResponse> {
    return Promise.reject(apiError(503, 'AI_NOT_CONFIGURED', 'The AI assistant is not configured on this server.'));
  }
}

/**
 * Provider choice (documented in backend/.env.example):
 *  - AI_PROVIDER=mock                      -> Mock
 *  - AI_PROVIDER=anthropic + key           -> Anthropic;  without a key -> 503 AI_NOT_CONFIGURED on use
 *  - AI_PROVIDER unset + ANTHROPIC_API_KEY -> Anthropic
 *  - AI_PROVIDER unset, no key             -> Mock (dev, CI, demos)
 */
export function selectAiProvider(env: Env = process.env, fetchFn?: FetchLike): AiProvider {
  const choice = (env.AI_PROVIDER ?? '').trim().toLowerCase();
  const key = (env.ANTHROPIC_API_KEY ?? '').trim();
  if (choice === 'mock') return new MockAiProvider();
  if (choice === 'anthropic') {
    return key ? new AnthropicProvider({ apiKey: key, model: env.AI_MODEL, fetchFn }) : new UnconfiguredAiProvider();
  }
  if (key) return new AnthropicProvider({ apiKey: key, model: env.AI_MODEL, fetchFn });
  return new MockAiProvider();
}
