import { QueueStatus } from '@prisma/client';
import type { PartyGroup } from './queue-math';

export const ACTIVE_STATUSES: QueueStatus[] = ['WAITING', 'ON_HOLD', 'CALLED'];
export const CLOSED_STATUSES: QueueStatus[] = ['SEATED', 'CANCELLED', 'NO_SHOW'];

export const isActiveStatus = (s: QueueStatus | string): boolean => (ACTIVE_STATUSES as string[]).includes(s);

/** PLAN 2.4 QueueEntryView. */
export interface QueueEntryView {
  id: string;
  token: string;
  guestName: string;
  phoneMasked: string | null;
  partySize: number;
  group: PartyGroup;
  area: { id: string; name: string } | null;
  notes: string | null;
  whatsappConsent: boolean;
  source: 'HOST' | 'SELF';
  status: QueueStatus;
  position: number | null;
  etaMinutes: number | null;
  quotedMinutes: number;
  waitedMinutes: number;
  callCount: number;
  calledAt: string | null;
  graceUntil: string | null;
  graceOver: boolean;
  graceExtended: boolean;
  lastReply: string | null;
  lastMessage: { kind: string | null; status: string; channel: string } | null;
  table: { id: string; name: string } | null;
  tab: { id: string; number: string } | null;
  createdAt: string;
  seatedAt: string | null;
  closedAt: string | null;
}

export interface QueueStats {
  waiting: number;
  avgWaitMinutes: number;
  longestWaitMinutes: number;
  seatedToday: number;
  noShows: number;
}

/** PLAN 2.7 MonitorView. Short names only. */
export interface MonitorView {
  outletName: string;
  now: string;
  languages: string[];
  nowCalling: { token: string; name: string }[];
  waiting: { token: string; name: string; partySize: number; status: QueueStatus; etaMinutes: number | null }[];
  upNext: { token: string; name: string; partySize: number }[];
  promo: string[];
  /** Legal drinking age shown in the footer (guest ordering setting). */
  minAge: number;
  selfJoinUrl: string | null;
}

/** What Q-C's QueueInboundService answers to the dev endpoint (and the webhook). */
export interface QueueInboundResult {
  /** Phase 6: CONFIRM is a booking reply (see reservationId). */
  handled: 'STATUS' | 'CANCEL' | 'LATE' | 'CONFIRM' | 'UNKNOWN';
  entryId: string | null;
  /** Phase 6: set when the reply was routed to a booking instead of a queue entry. */
  reservationId?: string | null;
}

/** Injection token Q-C binds (useExisting QueueInboundService) so the dev endpoint needs no import of it. */
export const QUEUE_INBOUND = 'QUEUE_INBOUND_HANDLER';
export interface QueueInboundHandler {
  handle(phoneE164: string, text: string): Promise<QueueInboundResult>;
}
