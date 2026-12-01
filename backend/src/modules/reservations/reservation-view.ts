import { maskPhone } from '../queue/queue-view';
import { ReservationRow, ReservationView } from './reservations.types';

/** Pure view builder (PLAN 2.5). No I/O. */
export interface ViewContext {
  now: Date;
  area: { id: string; name: string } | null;
  tables: { id: string; name: string; seats: number }[];
  lastMessage: { kind: string | null; status: string } | null;
  /** `depositFor(partySize, cfg)` for the outlet. */
  requiredDeposit: number;
  holdMinutes: number;
}

export const money2 = (v: { toString(): string } | number | null | undefined): string | null =>
  v === null || v === undefined ? null : Number(v.toString()).toFixed(2);

export function toReservationView(r: ReservationRow, c: ViewContext): ReservationView {
  const open = r.status === 'UNCONFIRMED' || r.status === 'CONFIRMED';
  const ids = new Set(r.tables.map((t) => t.tableId));
  return {
    id: r.id,
    guestName: r.guestName,
    phoneMasked: maskPhone(r.phoneE164),
    partySize: r.partySize,
    startAt: r.startAt.toISOString(),
    endAt: r.endAt.toISOString(),
    area: c.area,
    tables: c.tables.filter((t) => ids.has(t.id)),
    needsTables: open && ids.size === 0,
    occasion: r.occasion,
    notes: r.notes,
    status: r.status,
    source: r.source,
    deposit: {
      status: r.depositStatus,
      amount: money2(r.depositAmount),
      method: r.depositMethod,
      required: money2(c.requiredDeposit) as string,
    },
    customer: r.customer ? { id: r.customer.id, name: r.customer.name, tier: r.customer.tierKey } : null,
    whatsappConsent: r.whatsappConsent,
    lastReply: r.lastReply,
    lastMessage: c.lastMessage,
    holdOver: open && c.now.getTime() >= r.startAt.getTime() + c.holdMinutes * 60_000,
    createdAt: r.createdAt.toISOString(),
  };
}
