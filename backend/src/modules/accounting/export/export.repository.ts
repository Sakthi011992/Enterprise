import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../../prisma/prisma.service';
import { BookScope, bookEntryWhere } from '../book';

/** Read-only data access for the Tally and CSV exports. */
@Injectable()
export class ExportRepository {
  constructor(private prisma: PrismaService) {}

  /** Journals dated in the range (and in the book, when given), in posting order, with their lines. */
  journalsBetween(from: Date, to: Date, book?: BookScope) {
    return this.prisma.journalEntry.findMany({
      where: { date: { gte: from, lte: to }, ...bookEntryWhere(book) },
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
