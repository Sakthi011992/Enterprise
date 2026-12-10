import { Injectable, Logger, Optional } from '@nestjs/common';
import { EntitlementService } from '../entitlements/entitlement.service';
import { AlertService } from '../support/alert.service';

export interface PlatformAlertInput {
  tenantId?: string | null;
  kind: 'INCIDENT' | 'CHECK_FAILED' | 'FLAG_ROLLBACK' | 'DUNNING' | 'PLAN_REQUEST';
  severity: 'P1' | 'P2' | 'P3';
  title: string;
  detail?: string;
}

/**
 * The only place the platform module touches other workstreams' services (S-C `EntitlementService`, S-D `AlertService`).
 * Both are injected with @Optional() and become no-ops when absent, so specs can build services without them. Never throws.
 */
@Injectable()
export class PlatformHooks {
  private readonly logger = new Logger(PlatformHooks.name);

  constructor(
    @Optional() private readonly entitlements?: EntitlementService,
    @Optional() private readonly alerts?: AlertService,
  ) {}

  /** Drops the cached entitlements of one tenant (no argument: all tenants). */
  async invalidate(tenantId?: string): Promise<void> {
    try {
      await Promise.resolve(this.entitlements?.invalidate(tenantId));
    } catch (err) {
      this.logger.warn(`Entitlement invalidate failed: ${(err as Error).message}`);
    }
  }

  async raiseAlert(alert: PlatformAlertInput): Promise<void> {
    try {
      await this.alerts?.raise(alert);
    } catch (err) {
      this.logger.warn(`Alert raise failed (${alert.kind}): ${(err as Error).message}`);
    }
  }
}
