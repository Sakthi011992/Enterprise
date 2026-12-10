/** Provider-neutral shapes for the AI assistant (docs/phase-11/PLAN.md 2.7). Content blocks follow Anthropic's format. */

export const AI_PROVIDER = 'AI_PROVIDER';

export type AiBlock =
  | { type: 'text'; text: string }
  | { type: 'image'; source: { type: 'base64'; media_type: string; data: string } }
  | { type: 'document'; source: { type: 'base64'; media_type: 'application/pdf'; data: string } }
  | { type: 'tool_use'; id: string; name: string; input: Record<string, unknown> }
  | { type: 'tool_result'; tool_use_id: string; content: string };

export interface AiMessageIn {
  role: 'user' | 'assistant';
  content: string | AiBlock[];
}

/** Anthropic tool format. */
export interface AiToolDef {
  name: string;
  description: string;
  input_schema: Record<string, unknown>;
}

export interface AiToolCall {
  id: string;
  name: string;
  input: Record<string, unknown>;
}

/** `purpose` is only read by the Mock provider (to pick a deterministic reply); real providers ignore it. */
export type AiPurpose = 'chat' | 'mapping' | 'summary';

export interface AiRequest {
  system: string;
  messages: AiMessageIn[];
  tools?: AiToolDef[];
  /** Forces the model to call this tool. */
  toolChoice?: string;
  maxTokens: number;
  purpose?: AiPurpose;
}

export interface AiResponse {
  content: string;
  toolCalls: AiToolCall[];
  usage: { input: number; output: number };
}

export interface AiProvider {
  readonly kind: 'anthropic' | 'mock' | 'unconfigured';
  complete(req: AiRequest): Promise<AiResponse>;
}
