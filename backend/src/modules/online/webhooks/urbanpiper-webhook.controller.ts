import { Body, Controller, HttpCode, Param, Post } from '@nestjs/common';
import { Public } from '../../../common/decorators/public.decorator';
import { apiError } from '../../../common/filters/api-error';
import { OnlineWebhookService } from './online-webhook.service';
import { WebhooksRepository } from './webhooks.repository';

/**
 * Public UrbanPiper webhook: one URL for orders, status changes, rider updates and menu / item / store callbacks.
 * The token in the path is the only credential; it identifies the tenant (`channel_credentials.webhookToken`).
 */
@Public()
@Controller('webhooks/channels')
export class UrbanPiperWebhookController {
  constructor(
    private repo: WebhooksRepository,
    private webhooks: OnlineWebhookService,
  ) {}

  @Post('urbanpiper/:token')
  @HttpCode(200)
  async receive(@Param('token') token: string, @Body() body: unknown) {
    const credential = await this.repo.credentialByToken('URBANPIPER', token);
    if (!credential) throw apiError(404, 'WEBHOOK_NOT_FOUND', 'Unknown webhook');
    return this.webhooks.handle(credential.tenantId, body, { providers: ['URBANPIPER'] });
  }
}
