import { JournalSource, Prisma } from '@prisma/client';

/**
 * Edits are reverse + post (journals are immutable). `LedgerService.post` is idempotent on (source, sourceId), so
 * every re-post needs a fresh sourceId. Scheme (shared by bills and expenses):
 *   v1 = `<baseId>`   (what the original posting used: the bill / expense id)
 *   v2 = `<baseId>:v2`, v3 = `<baseId>:v3`, ...
 * The live entry is the newest non-reversal entry of that family that has no reversal pointing at it.
 */
export interface LiveJournal {
  id: string;
  date: Date;
  lines: {
    accountId: string;
    debit: Prisma.Decimal;
    credit: Prisma.Decimal;
    partyType: string | null;
    partyId: string | null;
    memo: string | null;
  }[];
}

export interface JournalFamily {
  live: LiveJournal | null;
  /** sourceId for the next posting of this family. */
  nextSourceId: string;
}

export async function findJournalFamily(
  tx: Prisma.TransactionClient,
  tenantId: string,
  source: JournalSource,
  baseId: string,
): Promise<JournalFamily> {
  const entries = await tx.journalEntry.findMany({
    where: {
      tenantId,
      source,
      reversalOfId: null,
      OR: [{ sourceId: baseId }, { sourceId: { startsWith: `${baseId}:v` } }],
    },
    orderBy: { createdAt: 'asc' },
    include: { lines: true },
  });
  if (!entries.length) return { live: null, nextSourceId: baseId };
  const reversals = await tx.journalEntry.findMany({
    where: { tenantId, reversalOfId: { in: entries.map((e) => e.id) } },
    select: { reversalOfId: true },
  });
  const reversed = new Set(reversals.map((r) => r.reversalOfId));
  const alive = entries.filter((e) => !reversed.has(e.id));
  const live = alive.length ? alive[alive.length - 1] : null;
  return {
    live: live
      ? {
          id: live.id,
          date: live.date,
          lines: live.lines.map((l) => ({
            accountId: l.accountId,
            debit: l.debit,
            credit: l.credit,
            partyType: l.partyType,
            partyId: l.partyId,
            memo: l.memo,
          })),
        }
      : null,
    nextSourceId: `${baseId}:v${entries.length + 1}`,
  };
}
