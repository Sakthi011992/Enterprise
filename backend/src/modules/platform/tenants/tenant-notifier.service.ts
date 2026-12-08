import { Injectable, Logger } from '@nestjs/common';
import { TenantsRepository } from './tenants.repository';

/** Notices to a tenant's admins (Notification rows for holders of `subscription.view`). Never throws. */
@Injectable()
export class TenantNotifier {
  private readonly logger = new Logger(TenantNotifier.name);

  constructor(private repo: TenantsRepository) {}

  async notify(tenantId: string, title: string, body?: string, data?: Record<string, unknown>): Promise<void> {
    try {
      await this.repo.createNotification({ tenantId, type: 'subscription', title, body, data });
    } catch (err) {
      this.logger.warn(`Tenant notification failed for ${tenantId}: ${(err as Error).message}`);
    }
  }
}
