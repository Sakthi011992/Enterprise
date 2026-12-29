import { forwardRef, Logger, Module } from '@nestjs/common';
import { QUEUE_INBOUND } from '../queue/queue.types';
import { QueueConfigModule } from '../queue-config/queue-config.module';
import { QueueModule } from '../queue/queue.module';
import { LogMessageProvider } from './providers/log.provider';
import { MessageProvider, whatsappIsLive, QUEUE_SMS_PROVIDER, QUEUE_WHATSAPP_PROVIDER } from './providers/message-provider';
import { MetaWhatsAppProvider } from './providers/meta.provider';
import { QueueInboundService } from './queue-inbound.service';
import { QueueMessagingRepository } from './queue-messaging.repository';
import { QueueMessagingService } from './queue-messaging.service';
import { QueueSenderService } from './queue-sender.service';
import { WhatsAppWebhookController } from './whatsapp-webhook.controller';

function metaProvider(): MetaWhatsAppProvider {
  const meta = new MetaWhatsAppProvider();
  const missing = meta.missingConfig();
  if (missing.length) new Logger('MetaWhatsApp').warn(`WhatsApp is on but not fully set up. Empty: ${missing.join(', ')}`);
  return meta;
}

/**
 * Walk-in queue messaging (PLAN 2.5): outbox, drivers, sender job, WhatsApp webhook, inbound replies.
 * Imports QueueModule with forwardRef (QueueModule imports this module back for `enqueue`).
 */
@Module({
  imports: [QueueConfigModule, forwardRef(() => QueueModule)],
  controllers: [WhatsAppWebhookController],
  providers: [
    QueueMessagingRepository,
    QueueMessagingService,
    QueueSenderService,
    QueueInboundService,
    // Q-B's dev endpoint (POST /queue/dev/inbound) injects the inbound handler by this token.
    { provide: QUEUE_INBOUND, useExisting: QueueInboundService },
    {
      provide: QUEUE_WHATSAPP_PROVIDER,
      inject: [QueueMessagingRepository],
      useFactory: (repo: QueueMessagingRepository): MessageProvider =>
        whatsappIsLive() ? metaProvider() : new LogMessageProvider('WHATSAPP', repo),
    },
    {
      provide: QUEUE_SMS_PROVIDER,
      inject: [QueueMessagingRepository],
      // Only the log driver exists this phase, whatever SMS_DRIVER says.
      useFactory: (repo: QueueMessagingRepository): MessageProvider => new LogMessageProvider('SMS', repo),
    },
  ],
  exports: [QueueMessagingService, QueueInboundService, QUEUE_INBOUND],
})
export class QueueMessagingModule {}
