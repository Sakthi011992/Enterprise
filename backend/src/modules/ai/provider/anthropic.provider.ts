import { Logger } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';
import { AiBlock, AiProvider, AiRequest, AiResponse, AiToolCall } from './ai-provider';

export const ANTHROPIC_URL = 'https://api.anthropic.com/v1/messages';
export const ANTHROPIC_VERSION = '2023-06-01';
export const DEFAULT_AI_MODEL = 'claude-sonnet-5-5';
const TIMEOUT_MS = 60_000;
const RETRY_DELAY_MS = 800;

export type FetchLike = (
  url: string,
  init: { method: string; headers: Record<string, string>; body?: string; signal?: AbortSignal },
) => Promise<{ status: number; ok: boolean; text(): Promise<string> }>;

export interface AnthropicOptions {
  apiKey: string;
  model?: string;
  fetchFn?: FetchLike;
  timeoutMs?: number;
  retryDelayMs?: number;
}

interface AnthropicBody {
  content?: ({ type: 'text'; text: string } | { type: 'tool_use'; id: string; name: string; input: Record<string, unknown> })[];
  usage?: { input_tokens?: number; output_tokens?: number };
}

/** Claude through plain fetch. 60 s timeout; one retry on 429 and 5xx. */
export class AnthropicProvider implements AiProvider {
  readonly kind = 'anthropic' as const;
  private readonly logger = new Logger('AnthropicProvider');
  private readonly fetchFn: FetchLike;
  private readonly model: string;
  private readonly timeoutMs: number;
  private readonly retryDelayMs: number;

  constructor(private opts: AnthropicOptions) {
    // Resolved at call time so a spec can replace global.fetch.
    this.fetchFn = opts.fetchFn ?? ((url, init) => fetch(url, init) as ReturnType<FetchLike>);
    this.model = opts.model?.trim() || DEFAULT_AI_MODEL;
    this.timeoutMs = opts.timeoutMs ?? TIMEOUT_MS;
    this.retryDelayMs = opts.retryDelayMs ?? RETRY_DELAY_MS;
  }

  /** The exact JSON body sent to the API (exposed for specs). */
  buildBody(req: AiRequest): Record<string, unknown> {
    return {
      model: this.model,
      max_tokens: req.maxTokens,
      system: req.system,
      messages: req.messages.map((m) => ({ role: m.role, content: m.content })),
      ...(req.tools && req.tools.length > 0 ? { tools: req.tools } : {}),
      ...(req.toolChoice ? { tool_choice: { type: 'tool', name: req.toolChoice } } : {}),
    };
  }

  async complete(req: AiRequest): Promise<AiResponse> {
    const body = JSON.stringify(this.buildBody(req));
    let res = await this.once(body);
    if (res.status === 429 || res.status >= 500) {
      this.logger.warn(`Anthropic answered ${res.status}, retrying once`);
      if (this.retryDelayMs > 0) await new Promise((r) => setTimeout(r, this.retryDelayMs));
      res = await this.once(body);
    }
    if (!res.ok) {
      throw apiError(502, 'AI_PROVIDER_ERROR', 'The AI provider could not answer. Try again in a moment.', { status: res.status });
    }
    let parsed: AnthropicBody;
    try {
      parsed = JSON.parse(await res.text()) as AnthropicBody;
    } catch {
      throw apiError(502, 'AI_PROVIDER_ERROR', 'The AI provider sent an unreadable answer.');
    }
    const blocks = parsed.content ?? [];
    const text = blocks
      .filter((b): b is { type: 'text'; text: string } => b.type === 'text')
      .map((b) => b.text)
      .join('\n')
      .trim();
    const toolCalls: AiToolCall[] = blocks
      .filter((b): b is { type: 'tool_use'; id: string; name: string; input: Record<string, unknown> } => b.type === 'tool_use')
      .map((b) => ({ id: b.id, name: b.name, input: b.input ?? {} }));
    return {
      content: text,
      toolCalls,
      usage: { input: parsed.usage?.input_tokens ?? 0, output: parsed.usage?.output_tokens ?? 0 },
    };
  }

  private async once(body: string) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);
    try {
      return await this.fetchFn(ANTHROPIC_URL, {
        method: 'POST',
        headers: {
          'x-api-key': this.opts.apiKey,
          'anthropic-version': ANTHROPIC_VERSION,
          'content-type': 'application/json',
        },
        body,
        signal: controller.signal,
      });
    } catch (err) {
      if ((err as { name?: string }).name === 'AbortError') {
        throw apiError(504, 'AI_TIMEOUT', 'The AI provider took too long to answer.');
      }
      throw apiError(502, 'AI_PROVIDER_ERROR', 'The AI provider could not be reached.');
    } finally {
      clearTimeout(timer);
    }
  }
}

/** Builders for the file blocks (PLAN 2.7): PDFs as `document`, images as `image`. */
export function fileBlock(mime: string, data: Buffer): AiBlock | null {
  const b64 = data.toString('base64');
  if (mime === 'application/pdf') return { type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: b64 } };
  if (mime.startsWith('image/')) return { type: 'image', source: { type: 'base64', media_type: mime, data: b64 } };
  return null;
}
