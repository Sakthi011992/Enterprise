import { Controller, Get, Headers, HttpCode, Logger, Post, Query, Req, Res, RawBodyRequest } from '@nestjs/common';
import { Request, Response } from 'express';
import { Public } from '../../common/decorators/public.decorator';
import { apiError } from '../../common/filters/api-error';
import { QueueInboundService } from './queue-inbound.service';
import { QueueMessagingRepository } from './queue-messaging.repository';
import { maskPhone } from './queue-templates';
import { verifyWhatsAppSignature } from './whatsapp-signature';

interface MetaStatus {
  id?: string;
  status?: string;
  errors?: { code?: number; title?: string; message?: string }[];
}
interface MetaMessage {
  from?: string;
  type?: string;
  text?: { body?: string };
}
interface MetaPayload {
  entry?: { changes?: { value?: { statuses?: MetaStatus[]; messages?: MetaMessage[] } }[] }[];
}

/** Meta WhatsApp Cloud API webhook. Raw body comes from `NestFactory.create(..., { rawBody: true })`. */
@Public()
@Controller('webhooks/whatsapp')
export class WhatsAppWebhookController {
  private readonly logger = new Logger(WhatsAppWebhookController.name);

  constructor(
    private inbound: QueueInboundService,
    private repo: QueueMessagingRepository,
  ) {}

  @Get()
  verify(
    @Query('hub.mode') mode: string | undefined,
    @Query('hub.verify_token') token: string | undefined,
    @Query('hub.challenge') challenge: string | undefined,
    @Res() res: Response,
  ): void {
    const expected = process.env.WHATSAPP_VERIFY_TOKEN;
    if (mode === 'subscribe' && expected && token === expected && challenge !== undefined) {
      res.status(200).type('text/plain').send(String(challenge));
      return;
    }
    throw apiError(403, 'WEBHOOK_VERIFY_FAILED', 'Verification failed');
  }

  @Post()
  @HttpCode(200) // Meta's webhook docs ask for 200; Nest answers a POST with 201 by default
  async receive(
    @Req() req: RawBodyRequest<Request>,
    @Headers('x-hub-signature-256') signature: string | undefined,
  ): Promise<{ received: true }> {
    if (!verifyWhatsAppSignature(req.rawBody, signature, process.env.WHATSAPP_APP_SECRET)) {
      throw apiError(401, 'WEBHOOK_SIGNATURE_INVALID', 'Invalid signature');
    }
    await this.process(req.body as MetaPayload);
    return { received: true };
  }

  /** Each item is isolated: one bad message must not make Meta retry the whole batch. */
  async process(payload: MetaPayload): Promise<void> {
    for (const entry of payload?.entry ?? []) {
      for (const change of entry.changes ?? []) {
        for (const st of change.value?.statuses ?? []) {
          try {
            await this.applyStatus(st);
          } catch (e) {
            this.logger.warn(`WhatsApp status update failed: ${(e as Error).message}`);
          }
        }
        for (const m of change.value?.messages ?? []) {
          if (m.type !== 'text' || !m.from) continue;
          try {
            await this.inbound.handle(`+${m.from.replace(/^\+/, '')}`, m.text?.body ?? '');
          } catch (e) {
            this.logger.warn(`WhatsApp inbound from ${maskPhone(`+${m.from}`)} failed: ${(e as Error).message}`);
          }
        }
      }
    }
  }

  private async applyStatus(st: MetaStatus): Promise<void> {
    if (!st.id) return;
    if (st.status === 'delivered') await this.repo.advanceStatus(st.id, 'DELIVERED');
    else if (st.status === 'read') await this.repo.advanceStatus(st.id, 'READ');
    else if (st.status === 'failed') {
      const err = st.errors?.[0];
      // The code is what Meta's help pages are indexed by (131026 = not on WhatsApp, 131042 = no payment method).
      const reason = `${err?.code ? `Meta ${err.code}: ` : ''}${err?.title ?? err?.message ?? 'Delivery failed'}`;
      this.logger.warn(`WhatsApp could not deliver message ${st.id}: ${reason}`);
      await this.repo.advanceStatus(st.id, 'FAILED', reason);
    }
  }
}
