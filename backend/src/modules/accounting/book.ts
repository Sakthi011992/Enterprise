import { OutletOwnership, Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';

/**
 * Books (docs/phase-9/PLAN.md 2.6). A journal entry belongs to the company book when it has no outlet or its outlet is
 * company-owned; a franchise outlet's entries are the franchisee's book. `book=company` (the default) or
 * `book=outlet:<id>` selects one.
 */
export const BOOK_PATTERN = /^(company|outlet:[0-9a-fA-F-]{36})$/;

/** What the request asked for, before the caller's own outlet is considered. */
export type BookRequest = { kind: 'company' } | { kind: 'outlet'; outletId: string };

/**
 * What the repositories filter by. The company book carries the tenant's franchise outlet ids because a journal entry
 * has no outlet relation to join on.
 */
export type BookScope = { kind: 'company'; franchiseOutletIds: string[] } | { kind: 'outlet'; outletId: string };

/** Parses the `book` query value. Missing or empty means the company book. 400 BOOK_INVALID otherwise. */
export function parseBook(raw?: string | null): BookRequest {
  const v = (raw ?? '').trim();
  if (v === '' || v === 'company') return { kind: 'company' };
  if (!BOOK_PATTERN.test(v)) {
    throw apiError(400, 'BOOK_INVALID', 'book must be "company" or "outlet:<outlet id>"', { book: v });
  }
  return { kind: 'outlet', outletId: v.slice('outlet:'.length) };
}

/**
 * A franchise session is forced to its own outlet's book whatever it asked for; everyone else gets what they asked
 * for. `franchiseOutletIds` is only used for the company book.
 */
export function effectiveBook(
  request: BookRequest,
  own: { outletId: string; ownership: OutletOwnership | null },
  franchiseOutletIds: string[],
): BookScope {
  if (own.ownership === OutletOwnership.FRANCHISE) return { kind: 'outlet', outletId: own.outletId };
  return request.kind === 'outlet' ? request : { kind: 'company', franchiseOutletIds };
}

/** True when an entry posted at `entryOutletId` is in the book. */
export function entryInBook(book: BookScope, entryOutletId: string | null): boolean {
  if (book.kind === 'outlet') return entryOutletId === book.outletId;
  return entryOutletId === null || !book.franchiseOutletIds.includes(entryOutletId);
}

/**
 * Prisma filter for JournalEntry rows in the book, optionally narrowed to one outlet inside it (the legacy `outletId`
 * parameter keeps working inside the chosen book). `NOT IN` alone would drop entries without an outlet (SQL NULL
 * semantics), so the company book is spelled out as "no outlet or not a franchise outlet".
 */
export function bookEntryWhere(book: BookScope | undefined, outletId?: string): Prisma.JournalEntryWhereInput {
  if (!book) return outletId ? { outletId } : {};
  const all: Prisma.JournalEntryWhereInput[] = [];
  if (book.kind === 'outlet') {
    all.push({ outletId: book.outletId });
  } else if (book.franchiseOutletIds.length > 0) {
    all.push({ OR: [{ outletId: null }, { outletId: { notIn: book.franchiseOutletIds } }] });
  }
  if (outletId) all.push({ outletId });
  return all.length === 0 ? {} : { AND: all };
}
