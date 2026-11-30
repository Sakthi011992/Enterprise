import { Logger } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { QueueMessageKind } from '@prisma/client';
import { maskPhone } from '../queue-templates';
import { MessageProvider } from './message-provider';

/** What the log driver needs to simulate delivery receipts. */
export interface StatusSink {
  advanceStatus(providerId: string, status: 'DELIVERED' | 'READ'): Promise<void>;
}

export const LOG_DELIVERED_AFTER_MS = 2_000;
export const LOG_READ_AFTER_MS = 5_000;

/** Dev driver: logs the message (masked number only), then fakes DELIVERED after 2 s and READ after 5 s. */
export class LogMessageProvider implements MessageProvider {
  private readonly logger = new Logger('QueueMessageLog');

  constructor(
    readonly channel: 'WHATSAPP' | 'SMS',
    private sink: StatusSink,
  ) {}

  async send(
    to: string,
    body: string,
    opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> },
  ): Promise<{ providerId: string }> {
    const providerId = `log-${randomUUID()}`;
    this.logger.log(`[${this.channel}] ${opts.kind} to ${maskPhone(to)} (${opts.locale}): ${body}`);
    this.later(LOG_DELIVERED_AFTER_MS, providerId, 'DELIVERED');
    this.later(LOG_READ_AFTER_MS, providerId, 'READ');
    return { providerId };
  }

  private later(ms: number, providerId: string, status: 'DELIVERED' | 'READ'): void {
    const t = setTimeout(() => {
      this.sink.advanceStatus(providerId, status).catch((e) => this.logger.warn(`Status update failed: ${(e as Error).message}`));
    }, ms);
    t.unref?.();
  }
}
