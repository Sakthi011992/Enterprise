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

  accountsByIds(ids: string[]) {
    return ids.length ? this.prisma.ledgerAccount.findMany({ where: { id: { in: ids } } }) : Promise.resolve([]);
  }

  vendorNames(ids: string[]) {
    return ids.length ? this.prisma.vendor.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } }) : Promise.resolve([]);
  }

  customerNames(ids: string[]) {
    return ids.length ? this.prisma.customer.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } }) : Promise.resolve([]);
  }
}
