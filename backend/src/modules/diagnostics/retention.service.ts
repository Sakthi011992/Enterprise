import { Injectable, Logger, Optional } from '@nestjs/common';
import { BlobStorageService } from '../../common/storage/blob-storage.service';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DAY_MS } from './diagnostics.types';

export const RETENTION = { diagnosticsDays: 30, checksDays: 14, aiFileDays: 7 } as const;
const AI_BATCH = 200;

/** Daily retention: diagnostic events 30 d, check runs 14 d, AI files 7 d (the stored file is deleted first). */
@Injectable()
export class RetentionService {
  private readonly logger = new Logger(RetentionService.name);

  constructor(
    private repo: DiagnosticsRepository,
    @Optional() private blobs?: BlobStorageService,
  ) {}

  runOnce(now: Date = new Date()): Promise<{ events: number; checks: number; aiFiles: number }> {
    return TenantContext.runAsSystem(async () => {
      const events = (await this.repo.deleteEventsBefore(new Date(now.getTime() - RETENTION.diagnosticsDays * DAY_MS))).count;
      const checks = (await this.repo.deleteChecksBefore(new Date(now.getTime() - RETENTION.checksDays * DAY_MS))).count;
      const aiFiles = await this.purgeAiFiles(now);
      return { events, checks, aiFiles };
    });
  }

  /** Deletes the stored file of each expired AiFile, then the rows whose file is gone (or could not exist). */
  private async purgeAiFiles(now: Date): Promise<number> {
    const createdBefore = new Date(now.getTime() - RETENTION.aiFileDays * DAY_MS);
    let total = 0;
    // Bounded loop: a batch that cannot be deleted must not spin forever.
    for (let i = 0; i < 20; i++) {
      const rows = await this.repo.expiredAiFiles(now, createdBefore, AI_BATCH);
      if (rows.length === 0) break;
      const done: string[] = [];
      for (const r of rows) {
        try {
          if (r.storageKey && this.blobs) await this.blobs.delete(r.storageKey);
          done.push(r.id);
        } catch (e) {
          // Keep the row so the next run retries the file instead of leaking it.
          this.logger.warn(`Could not delete AI file ${r.id}: ${(e as Error).message}`);
        }
      }
      if (done.length === 0) break;
      total += (await this.repo.deleteAiFiles(done)).count;
      if (rows.length < AI_BATCH) break;
    }
    return total;
  }
}
