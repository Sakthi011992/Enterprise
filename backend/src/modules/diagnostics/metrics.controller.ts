import { Controller, Get, Header, Headers } from '@nestjs/common';
import { timingSafeEqual } from 'crypto';
import { apiError } from '../../common/filters/api-error';
import { Public } from '../../common/decorators/public.decorator';
import { metrics } from '../../common/logging/metrics';
import { DiagnosticsRepository } from './diagnostics.repository';

export function tokenMatches(header: string | undefined, expected: string | undefined): boolean {
  if (!expected || !header) return false;
  const m = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (!m) return false;
  const a = Buffer.from(m[1]);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** GET /metrics (under the API prefix): Prometheus text, `Authorization: Bearer <METRICS_TOKEN>`. Off when unset. */
@Public()
@Controller('metrics')
export class MetricsController {
  constructor(private repo: DiagnosticsRepository) {}

  @Get()
  @Header('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
  async scrape(@Headers('authorization') authorization?: string): Promise<string> {
    if (!tokenMatches(authorization, process.env.METRICS_TOKEN)) {
      throw apiError(401, 'METRICS_UNAUTHORIZED', 'A valid metrics token is required');
    }
    const [outbox, sync] = await Promise.all([this.repo.countOutboxPending().catch(() => 0), this.repo.countSyncPending().catch(() => 0)]);
    return metrics.render([
      { name: 'queue_outbox_pending', help: 'Queued outbound messages', value: outbox },
      { name: 'channel_sync_pending', help: 'Pending channel sync jobs', value: sync },
    ]);
  }
}
