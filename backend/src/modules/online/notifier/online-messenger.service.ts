import { Injectable } from '@nestjs/common';
import { renderTemplate } from '../../queue-messaging/queue-templates';
import { OnlineMessagesRepository } from './online-messages.repository';

/** Puts own-ordering WhatsApp messages (OTP codes and order updates) into the Phase 5 outbox. No network here. */
@Injectable()
export class OnlineMessenger {
  constructor(private repo: OnlineMessagesRepository) {}

  /** ONLINE_OTP: variables {outlet} {code}. */
  async sendOtp(tenantId: string, toE164: string, vars: { outlet: string; code: string }): Promise<void> {
    await this.repo.createMessage({ tenantId, kind: 'ONLINE_OTP', toE164, body: renderTemplate('ONLINE_OTP', 'en', vars), locale: 'en', vars });
  }

  /** ONLINE_UPDATE: variables {number} {outlet} {message} {statusUrl}. */
  async sendUpdate(
    tenantId: string,
    toE164: string,
    vars: { number: string; outlet: string; message: string; statusUrl: string },
  ): Promise<void> {
    await this.repo.createMessage({ tenantId, kind: 'ONLINE_UPDATE', toE164, body: renderTemplate('ONLINE_UPDATE', 'en', vars), locale: 'en', vars });
  }
}
