import { QueueEntry } from '@prisma/client';
import { estimateWait, partyGroup } from './queue-math';
import { isActiveStatus, QueueEntryView } from './queue.types';

/** Pure helpers: masking, position/ETA and the entry view. No I/O. */

export const SEATINGS_WINDOW_MS = 2 * 60 * 60 * 1000;

/** "+919876543210" -> "98••••••10": first 2 and last 2 digits of the national number. */
export function maskPhone(e164: string | null | undefined): string | null {
  if (!e164) return null;
  const digits = e164.replace(/\D/g, '');
  const national = digits.length > 10 ? digits.slice(-10) : digits;
  if (national.length <= 4) return '•'.repeat(national.length);
  return `${national.slice(0, 2)}${'•'.repeat(national.length - 4)}${national.slice(-2)}`;
}

/** Whole minutes waited: now - createdAt while open, closedAt (or seatedAt) - createdAt once closed. */
export function waitedMinutes(e: Pick<QueueEntry, 'createdAt' | 'status' | 'closedAt' | 'seatedAt'>, now: Date): number {
  const end = isActiveStatus(e.status) ? now : e.closedAt ?? e.seatedAt ?? now;
  return Math.max(0, Math.floor((end.getTime() - e.createdAt.getTime()) / 60_000));
}

export interface Seating {
  partySize: number;
  seatedAt: Date;
}

export interface Flow {
  position: number;
  /** Only WAITING entries have an ETA (ON_HOLD and CALLED do not). */
  etaMinutes: number | null;
}

/**
 * Position and ETA for every active entry. Position counts within the party group among WAITING + ON_HOLD +
 * CALLED entries by createdAt. The ETA of a WAITING entry uses the entries ahead in its group and the
 * seatings of that group in the last 2 hours.
 */
export function computeFlow(
  active: Pick<QueueEntry, 'id' | 'partySize' | 'status' | 'createdAt'>[],
  opts: { now: Date; defaultMinutesPerParty: number; seatings: Seating[] },
): Map<string, Flow> {
  const sorted = [...active]
    .filter((e) => isActiveStatus(e.status))
    .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime() || a.id.localeCompare(b.id));
  const since = opts.now.getTime() - SEATINGS_WINDOW_MS;
  const seatByGroup = new Map<string, Date[]>();
  for (const s of opts.seatings) {
    if (s.seatedAt.getTime() < since) continue;
    const g = partyGroup(s.partySize);
    seatByGroup.set(g, [...(seatByGroup.get(g) ?? []), s.seatedAt]);
  }
  const seen = new Map<string, number>();
  const out = new Map<string, Flow>();
  for (const e of sorted) {
    const g = partyGroup(e.partySize);
    const ahead = seen.get(g) ?? 0;
    seen.set(g, ahead + 1);
    out.set(e.id, {
      position: ahead + 1,
      etaMinutes:
        e.status === 'WAITING'
          ? estimateWait({
              aheadInGroup: ahead,
              recentSeatings: seatByGroup.get(g) ?? [],
              now: opts.now,
              defaultMinutesPerParty: opts.defaultMinutesPerParty,
            })
          : null,
    });
  }
  return out;
}

/** ETA a new joiner of this group would be quoted right now. */
export function quoteFor(
  partySize: number,
  active: Pick<QueueEntry, 'partySize' | 'status'>[],
  opts: { now: Date; defaultMinutesPerParty: number; seatings: Seating[] },
): { position: number; etaMinutes: number } {
  const g = partyGroup(partySize);
  const ahead = active.filter((e) => isActiveStatus(e.status) && partyGroup(e.partySize) === g).length;
  const since = opts.now.getTime() - SEATINGS_WINDOW_MS;
  const recent = opts.seatings
    .filter((s) => partyGroup(s.partySize) === g && s.seatedAt.getTime() >= since)
    .map((s) => s.seatedAt);
  return {
    position: ahead + 1,
    etaMinutes: estimateWait({
      aheadInGroup: ahead,
      recentSeatings: recent,
      now: opts.now,
      defaultMinutesPerParty: opts.defaultMinutesPerParty,
    }),
  };
}

export interface ViewExtras {
  area?: { id: string; name: string } | null;
  table?: { id: string; name: string } | null;
  tab?: { id: string; number: string } | null;
  lastMessage?: { kind: string | null; status: string; channel: string } | null;
  flow?: Flow | null;
}

export function toEntryView(e: QueueEntry, now: Date, x: ViewExtras = {}): QueueEntryView {
  const active = isActiveStatus(e.status);
  const iso = (d: Date | null) => (d ? d.toISOString() : null);
  return {
    id: e.id,
    token: e.token,
    guestName: e.guestName,
    phoneMasked: maskPhone(e.phoneE164),
    partySize: e.partySize,
    group: partyGroup(e.partySize),
    area: e.areaId ? x.area ?? { id: e.areaId, name: '' } : null,
    notes: e.notes,
    whatsappConsent: e.whatsappConsent,
    source: e.source,
    status: e.status,
    position: active ? x.flow?.position ?? null : null,
    etaMinutes: active ? x.flow?.etaMinutes ?? null : null,
    quotedMinutes: e.quotedMinutes,
    waitedMinutes: waitedMinutes(e, now),
    callCount: e.callCount,
    calledAt: iso(e.calledAt),
    graceUntil: iso(e.graceUntil),
    graceOver: e.status === 'CALLED' && !!e.graceUntil && e.graceUntil.getTime() < now.getTime(),
    graceExtended: e.graceExtended,
    lastReply: e.lastReply,
    lastMessage: x.lastMessage ?? null,
    // Exact API shapes (PLAN 2.4): callers may pass richer rows (e.g. the tab just linked).
    table: e.tableId ? (x.table ? { id: x.table.id, name: x.table.name } : { id: e.tableId, name: '' }) : null,
    tab: e.tabId && x.tab ? { id: x.tab.id, number: x.tab.number } : null,
    createdAt: e.createdAt.toISOString(),
    seatedAt: iso(e.seatedAt),
    closedAt: iso(e.closedAt),
  };
}
