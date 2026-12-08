import { Module } from '@nestjs/common';
import { SyncModule } from '../sync/sync.module';
import { OnlineIngestService } from './online-ingest.service';
import { OnlineWebhookService } from './online-webhook.service';
import { UrbanPiperWebhookController } from './urbanpiper-webhook.controller';
import { WebhooksRepository } from './webhooks.repository';

/** Provider webhooks and order ingestion (PLAN 2.4). RealtimeService and OnlineHooks are global. */
@Module({
  imports: [SyncModule],
  controllers: [UrbanPiperWebhookController],
  providers: [WebhooksRepository, OnlineIngestService, OnlineWebhookService],
  exports: [OnlineWebhookService, OnlineIngestService],
})
export class WebhooksModule {}
