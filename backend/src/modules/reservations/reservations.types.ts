import { Reservation } from '@prisma/client';

/** A reservation row with the relations the views need. */
export type ReservationRow = Reservation & {
  tables: { tableId: string }[];
  customer?: { id: string; name: string; tierKey: string } | null;
};

/** PLAN 2.5 ReservationView. */
export interface ReservationView {
  id: string;
  guestName: string;
  phoneMasked: string | null;
  partySize: number;
  startAt: string;
  endAt: string;
  area: { id: string; name: string } | null;
  tables: { id: string; name: string; seats: number }[];
  /** True when no table is assigned yet (the host must pick one). */
  needsTables: boolean;
  occasion: string | null;
  notes: string | null;
  status: string;
  source: string;
  deposit: { status: string; amount: string | null; method: string | null; required: string };
  customer: { id: string; name: string; tier: string } | null;
  whatsappConsent: boolean;
  lastReply: string | null;
  lastMessage: { kind: string | null; status: string } | null;
  holdOver: boolean;
  createdAt: string;
}

/** Statuses that hold a table and still need the guest or the host. */
export const OPEN_STATUSES = ['UNCONFIRMED', 'CONFIRMED'] as const;
export const ACTIVE_STATUSES = ['UNCONFIRMED', 'CONFIRMED', 'SEATED'] as const;
