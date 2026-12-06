import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';

/**
 * One numbering series per prefix (PLAN 2.1, D-5 as integrated): `seriesKey = "<tenantId>:<prefix>"`. Orders without an
 * outlet (legacy rows only) use "<tenantId>:legacy".
 */
/**
 * One numbering series per invoice prefix in a tenant: outlets with their own prefix get their own series, and
 * outlets that still share a prefix share one series, so a number can never repeat under a prefix.
 */
export function invoiceSeriesKey(tenantId: string, prefix: string): string {
  return `${tenantId}:${prefix}`;
}

@Injectable()
export class InvoiceNumberService {
  /**
   * Allocates the next gap-free sequential number for a country profile in one outlet series.
   * Must be called inside a Prisma interactive transaction. The increment is a single atomic upsert, so two
   * payments racing on the same outlet cannot take the same number.
   */
  async next(
    tx: Prisma.TransactionClient,
    countryProfileId: string,
    seriesKey: string,
    prefix: string,
    resetPeriod: string,
  ): Promise<string> {
    const periodKey = this.periodKey(resetPeriod);

    const counter = await tx.invoiceCounter.upsert({
      where: { countryProfileId_seriesKey_periodKey: { countryProfileId, seriesKey, periodKey } },
      create: { countryProfileId, seriesKey, periodKey, lastSeq: 1 },
      update: { lastSeq: { increment: 1 } },
    });

    const seq = String(counter.lastSeq).padStart(6, '0');
    return periodKey ? `${prefix}/${periodKey}/${seq}` : `${prefix}/${seq}`;
  }

  private periodKey(resetPeriod: string): string {
    const now = new Date();
    const year = now.getFullYear();
    if (resetPeriod === 'CALENDAR_YEAR') return String(year);
    if (resetPeriod === 'FINANCIAL_YEAR') {
      // April–March financial year
      const fy = now.getMonth() >= 3 ? year : year - 1;
      return `${fy}-${String(fy + 1).slice(2)}`;
    }
    return '';
  }
}
