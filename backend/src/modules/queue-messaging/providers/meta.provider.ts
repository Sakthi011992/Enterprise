import { Logger } from '@nestjs/common';
import { QueueMessageKind } from '@prisma/client';
import { asLocale, TEMPLATE_KINDS, TEMPLATE_PARAMS } from '../queue-templates';
import { MessageProvider } from './message-provider';

const TEMPLATE_ENV: Partial<Record<QueueMessageKind, string>> = {
  TOKEN_CREATED: 'WHATSAPP_TPL_TOKEN_CREATED',
  CALLED: 'WHATSAPP_TPL_CALLED',
  NO_SHOW: 'WHATSAPP_TPL_NO_SHOW',
  // Phase 6 (parameter order: queue-templates.ts TEMPLATE_PARAMS)
  RES_CONFIRMED: 'WHATSAPP_TPL_RES_CONFIRMED',
  RES_REMINDER: 'WHATSAPP_TPL_RES_REMINDER',
};

/** WhatsApp Cloud API driver (Graph v20.0). Templates for TOKEN_CREATED/CALLED/NO_SHOW and RES_CONFIRMED/RES_REMINDER, text for the rest. */
export class MetaWhatsAppProvider implements MessageProvider {
  readonly channel = 'WHATSAPP' as const;
  private readonly logger = new Logger('MetaWhatsApp');

  constructor(private env: NodeJS.ProcessEnv = process.env) {}

  async send(
    to: string,
    body: string,
    opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> },
  ): Promise<{ providerId: string }> {
    const phoneNumberId = this.env.WHATSAPP_PHONE_NUMBER_ID;
    const token = this.env.WHATSAPP_TOKEN;
    if (!phoneNumberId || !token) throw new Error('WHATSAPP_PHONE_NUMBER_ID / WHATSAPP_TOKEN are not set');

    const recipient = to.replace(/^\+/, '');
    let payload: Record<string, unknown>;
    if (TEMPLATE_KINDS.has(opts.kind)) {
      const name = this.env[TEMPLATE_ENV[opts.kind] as string];
      if (!name) throw new Error(`${TEMPLATE_ENV[opts.kind]} is not set`);
      const params = (TEMPLATE_PARAMS[opts.kind] ?? []).map((k) => ({ type: 'text', text: opts.vars[k] ?? '-' }));
      payload = {
        messaging_product: 'whatsapp',
        to: recipient,
        type: 'template',
        template: {
          name,
          language: { code: asLocale(opts.locale) },
          components: params.length ? [{ type: 'body', parameters: params }] : [],
        },
      };
    } else {
      payload = {
        messaging_product: 'whatsapp',
        to: recipient,
        type: 'text',
        text: { body, preview_url: true },
      };
    }

    const res = await fetch(`https://graph.facebook.com/v20.0/${phoneNumberId}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    const text = await res.text();
    if (!res.ok) {
      this.logger.warn(`Meta send failed: HTTP ${res.status}`);
      throw new Error(`Meta HTTP ${res.status}: ${text.slice(0, 300)}`);
    }
    let id: string | undefined;
    try {
      id = (JSON.parse(text) as { messages?: { id?: string }[] }).messages?.[0]?.id;
    } catch {
      /* handled below */
    }
    if (!id) throw new Error('Meta response had no message id');
    return { providerId: id };
  }
}
