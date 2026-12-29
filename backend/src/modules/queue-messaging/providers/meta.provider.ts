import { Logger } from '@nestjs/common';
import { QueueMessageKind } from '@prisma/client';
import { asLocale, TEMPLATE_KINDS, TEMPLATE_PARAMS, templateParam } from '../queue-templates';
import { MessageProvider, PermanentSendError } from './message-provider';

/** Env variable that holds the approved template name of each kind (parameter order: queue-templates.ts TEMPLATE_PARAMS). */
export const TEMPLATE_ENV: Partial<Record<QueueMessageKind, string>> = {
  TOKEN_CREATED: 'WHATSAPP_TPL_TOKEN_CREATED',
  CALLED: 'WHATSAPP_TPL_CALLED',
  NO_SHOW: 'WHATSAPP_TPL_NO_SHOW',
  RES_CONFIRMED: 'WHATSAPP_TPL_RES_CONFIRMED',
  RES_REMINDER: 'WHATSAPP_TPL_RES_REMINDER',
  BILL_SHARED: 'WHATSAPP_TPL_BILL',
  // Optional: plain text is sent when these are not set.
  RES_CANCELLED: 'WHATSAPP_TPL_RES_CANCELLED',
  RES_NO_SHOW: 'WHATSAPP_TPL_RES_NO_SHOW',
  ONLINE_OTP: 'WHATSAPP_TPL_ONLINE_OTP',
  ONLINE_UPDATE: 'WHATSAPP_TPL_ONLINE_UPDATE',
};

/** Meta retires a Graph version about two years after release. v25.0 works until 29 Jul 2028; v20.0 ended 24 Sep 2026. */
export const DEFAULT_GRAPH_VERSION = 'v25.0';
const SEND_TIMEOUT_MS = 10_000;

/**
 * Meta error codes worth another try: rate limits (4, 80007, 130429, 131056), an unknown fault (131000), service down
 * (131016) and account maintenance (131057). Every other coded error needs a person: a wrong number, a template that
 * is not approved, an expired token, no payment method.
 */
const RETRYABLE_CODES = new Set([4, 80007, 130429, 131000, 131016, 131056, 131057]);

/** WhatsApp Cloud API driver. Sends the approved template of a kind when it has one, plain text otherwise. */
export class MetaWhatsAppProvider implements MessageProvider {
  readonly channel = 'WHATSAPP' as const;
  private readonly logger = new Logger('MetaWhatsApp');

  constructor(private env: NodeJS.ProcessEnv = process.env) {}

  /** Env variables still empty. Logged once at start so a half-finished setup is visible before a guest is affected. */
  missingConfig(): string[] {
    const base = ['WHATSAPP_TOKEN', 'WHATSAPP_PHONE_NUMBER_ID', 'WHATSAPP_APP_SECRET', 'WHATSAPP_VERIFY_TOKEN'];
    return [...base, ...Object.values(TEMPLATE_ENV)].filter((k) => !this.env[k]);
  }

  async send(
    to: string,
    body: string,
    opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> },
  ): Promise<{ providerId: string }> {
    const phoneNumberId = this.env.WHATSAPP_PHONE_NUMBER_ID;
    const token = this.env.WHATSAPP_TOKEN;
    if (!phoneNumberId || !token) throw new PermanentSendError('WHATSAPP_PHONE_NUMBER_ID / WHATSAPP_TOKEN are not set');

    const payload = { messaging_product: 'whatsapp', to: to.replace(/^\+/, ''), ...this.content(body, opts) };
    const version = this.env.WHATSAPP_GRAPH_VERSION || DEFAULT_GRAPH_VERSION;
    const res = await fetch(`https://graph.facebook.com/${version}/${phoneNumberId}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
      // Without a limit one hung call would hold up every message behind it.
      signal: AbortSignal.timeout(SEND_TIMEOUT_MS),
    });
    const text = await res.text();
    if (!res.ok) throw this.failure(res.status, text);
    let id: string | undefined;
    try {
      id = (JSON.parse(text) as { messages?: { id?: string }[] }).messages?.[0]?.id;
    } catch {
      /* handled below */
    }
    if (!id) throw new Error('Meta response had no message id');
    return { providerId: id };
  }

  private content(body: string, opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> }): Record<string, unknown> {
    const envKey = TEMPLATE_ENV[opts.kind];
    const name = envKey ? this.env[envKey] : undefined;
    if (!name) {
      if (TEMPLATE_KINDS.has(opts.kind)) throw new PermanentSendError(`${envKey} is not set`);
      return { type: 'text', text: { body, preview_url: true } };
    }
    const params = (TEMPLATE_PARAMS[opts.kind] ?? []).map((k) => ({ type: 'text', text: templateParam(opts.vars[k]) }));
    const components: Record<string, unknown>[] = params.length ? [{ type: 'body', parameters: params }] : [];
    // Authentication templates repeat the code in their "Copy code" button.
    if (opts.kind === 'ONLINE_OTP') components.push({ type: 'button', sub_type: 'url', index: '0', parameters: params });
    return { type: 'template', template: { name, language: { code: this.language(opts.locale) }, components } };
  }

  /**
   * Meta refuses a language the template was not approved in. WHATSAPP_TPL_LANGS lists the approved ones (default
   * "en"); an outlet set to another language gets the first of the list.
   */
  private language(locale: string): string {
    const approved = (this.env.WHATSAPP_TPL_LANGS || 'en').split(',').map((l) => l.trim()).filter(Boolean);
    const wanted = asLocale(locale);
    return approved.includes(wanted) ? wanted : approved[0] ?? 'en';
  }

  private failure(status: number, text: string): Error {
    let code: number | undefined;
    let message = text;
    try {
      const err = (JSON.parse(text) as { error?: { code?: number; message?: string } }).error;
      code = typeof err?.code === 'number' ? err.code : undefined;
      message = err?.message ?? text;
    } catch {
      /* not JSON (a gateway page): keep the raw text */
    }
    const summary = `Meta HTTP ${status}${code !== undefined ? ` (code ${code})` : ''}: ${message.slice(0, 250)}`;
    this.logger.warn(`Meta send failed: HTTP ${status}${code !== undefined ? `, code ${code}` : ''}`);
    const retry = status >= 500 || status === 429 || code === undefined || RETRYABLE_CODES.has(code);
    return retry ? new Error(summary) : new PermanentSendError(summary);
  }
}
