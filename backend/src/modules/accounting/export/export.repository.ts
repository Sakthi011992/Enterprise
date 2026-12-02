import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../../prisma/prisma.service';

/** Read-only data access for the Tally and CSV exports. */
@Injectable()
export class ExportRepository {
  constructor(private prisma: PrismaService) {}

  /** Journals dated in the range, in posting order, with their lines. */
  journalsBetween(from: Date, to: Date) {
    return this.prisma.journalEntry.findMany({
      where: { date: { gte: from, lte: to } },
      include: { lines: { orderBy: { id: 'asc' } } },
      orderBy: [{ date: 'asc' }, { number: 'asc' }],
    });
  }

  async accountsByIds(ids: string[]) {
    if (!ids.length) return [];
    return this.prisma.ledgerAccount.findMany({ where: { id: { in: ids } }, select: { id: true, code: true, name: true, tallyName: true } });
  }

  async vendorNames(ids: string[]): Promise<{ id: string; name: string }[]> {
    if (!ids.length) return [];
    return this.prisma.vendor.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
  }

  async customerNames(ids: string[]): Promise<{ id: string; name: string }[]> {
    if (!ids.length) return [];
    return this.prisma.customer.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
  }
}
