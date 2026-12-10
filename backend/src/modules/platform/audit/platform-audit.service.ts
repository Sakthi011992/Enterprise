import { Injectable, Logger } from '@nestjs/common';
import { PlatformAuditEntry, PlatformAuditRepository } from './platform-audit.repository';

/** Writes PlatformAuditLog rows. Never throws: an audit failure must not break the action (it is logged). */
@Injectable()
export class PlatformAuditService {
  private readonly logger = new Logger(PlatformAuditService.name);

  constructor(private repo: PlatformAuditRepository) {}

  async log(e: PlatformAuditEntry): Promise<void> {
    try {
      await this.repo.create(e);
    } catch (err) {
      this.logger.warn(`Platform audit write failed (${e.action}): ${(err as Error).message}`);
    }
  }
}
