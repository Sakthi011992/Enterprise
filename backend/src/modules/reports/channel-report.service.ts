import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { toDateOnly } from '../../common/pricing/business-date';
import { dayWindow } from '../orders/business-day-window';
import { buildChannelReport, ChannelReport } from './channel-report';
import { ReportsRepository } from './reports.repository';

const MAX_DAYS = 366;
const day = (d: Date) => d.toISOString().slice(0, 10);

/** GET /reports/channels: orders, net sales, cancellations, commission and realisation per channel. */
@Injectable()
export class ChannelReportService {
  constructor(private repo: ReportsRepository) {}

  async get(auth: AuthUser, from: string, to: string): Promise<ChannelReport> {
    for (const d of [from, to]) {
      if (Number.isNaN(Date.parse(`${d}T00:00:00Z`))) throw apiError(400, 'PERIOD_INVALID', `${d} is not a date`, { date: d });
    }
    if (from > to) throw apiError(400, 'PERIOD_INVALID', 'The period must end on or after it starts');
    if (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`) > (MAX_DAYS - 1) * 86_400_000) {
      throw apiError(400, 'PERIOD_TOO_LONG', `At most ${MAX_DAYS} days`);
    }

    const tz = await this.repo.outletTimezone(auth.outletId);
    const start = dayWindow(from, tz).start;
    const end = dayWindow(to, tz).end;
    const [paid, voided, cancelled, channels, settlements] = await Promise.all([
      this.repo.paidOrdersIn(auth.outletId, start, end),
      this.repo.voidedOrdersIn(auth.outletId, start, end),
      this.repo.cancelledOnlineIn(auth.outletId, start, end),
      this.repo.channelKinds(auth.outletId),
      this.repo.settlementsOverlapping(auth.outletId, toDateOnly(from), toDateOnly(to)),
    ]);
    const kindOf = new Map(channels.map((c) => [c.id, c.kind as string]));
    const fact = (o: { source: string | null; channelId: string | null; grandTotal: Prisma.Decimal }) => ({
      source: o.source,
      channelKind: o.channelId ? kindOf.get(o.channelId) ?? null : null,
      grandTotal: o.grandTotal,
    });

    return buildChannelReport({
      from,
      to,
      paid: paid.map(fact),
      voided: voided.map(fact),
      onlineCancelled: cancelled.map((c) => ({ kind: c.kind as string, total: c.total })),
      settlements: settlements.map((s) => ({
        channelKind: kindOf.get(s.channelId) ?? '',
        periodFrom: day(s.periodFrom),
        periodTo: day(s.periodTo),
        commission: s.commission,
        deductions: s.commissionGst.add(s.tds).add(s.otherDeductions),
      })),
    });
  }
}

