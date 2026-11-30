/** Pure walk-in queue logic (docs/phase-5/PLAN.md 2.3). No I/O, no framework imports. */

export type PartyGroup = 'A' | 'B' | 'C';
export type ReplyKeyword = 'STATUS' | 'CANCEL' | 'LATE' | 'UNKNOWN';

/** 7 -> "W-007", 1234 -> "W-1234" (3 digits minimum). */
export function queueToken(seq: number): string {
  return `W-${String(seq).padStart(3, '0')}`;
}

/** Highest trailing number among the tokens plus one; 1 when there are none. */
export function nextSeqFrom(tokens: string[]): number {
  let max = 0;
  for (const t of tokens) {
    const m = /(\d+)$/.exec(t);
    if (m) max = Math.max(max, Number(m[1]));
  }
  return max + 1;
}

/** Party size group: A 1-2, B 3-4, C 5+. */
export function partyGroup(size: number): PartyGroup {
  if (size <= 2) return 'A';
  if (size <= 4) return 'B';
  return 'C';
}

const SHORT_NAME_MAX = 14;

/** "Rahul Sharma" -> "Rahul S."; a single word stays as is. Trimmed, at most 14 characters. */
export function shortName(name: string): string {
  const words = name.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return '';
  const out = words.length === 1 ? words[0] : `${words[0]} ${words[words.length - 1][0].toUpperCase()}.`;
  return out.slice(0, SHORT_NAME_MAX).trim();
}

/**
 * Normalises a phone number to E.164. Spaces, dashes, dots and brackets are ignored.
 * 10 digits get the default country code; a "+" or 11 to 15 digits are taken as already international.
 * A country code never starts with 0, so such numbers are rejected. Anything else returns null.
 */
export function normalisePhone(input: string, defaultCountry = '91'): string | null {
  const raw = (input ?? '').trim();
  const hasPlus = raw.startsWith('+');
  const body = (hasPlus ? raw.slice(1) : raw).replace(/[\s\-.()]/g, '');
  if (!/^\d+$/.test(body)) return null;
  if (!hasPlus && body.length === 10) return `+${defaultCountry}${body}`;
  if (body.length < 11 || body.length > 15 || body.startsWith('0')) return null;
  return `+${body}`;
}

export interface EstimateWaitInput {
  /** Active entries of the same party group ahead of this one. */
  aheadInGroup: number;
  /** Seating times for the same group in the last 2 hours. */
  recentSeatings: Date[];
  now: Date;
  defaultMinutesPerParty: number;
}

const MIN_WAIT = 5;
const MAX_WAIT = 120;
const MIN_SEATINGS_FOR_RATE = 3;

/** Estimated wait in minutes: (ahead + 1) x seating interval, rounded up to 5, clamped to 5-120. */
export function estimateWait(input: EstimateWaitInput): number {
  const { aheadInGroup, recentSeatings, defaultMinutesPerParty } = input;
  let rate = defaultMinutesPerParty;
  if (recentSeatings.length >= MIN_SEATINGS_FOR_RATE) {
    const times = recentSeatings.map((d) => d.getTime());
    const span = Math.max(...times) - Math.min(...times);
    rate = span / 60_000 / (recentSeatings.length - 1);
  }
  const rounded = Math.ceil(((aheadInGroup + 1) * rate) / 5) * 5;
  return Math.min(MAX_WAIT, Math.max(MIN_WAIT, rounded));
}

export interface MatchTable {
  seats: number;
  areaId: string;
}
export interface MatchCandidate {
  id: string;
  partySize: number;
  areaId: string | null;
  createdAt: Date;
  status: string;
}

/**
 * Best waiting party for a freed table, or null. Eligible: WAITING, fits the seats, fills at least
 * ceil(seats x minFillRatio), and wants this area or Any. Exact area before Any, then longest
 * waited, then larger party.
 */
export function matchTable(table: MatchTable, candidates: MatchCandidate[], minFillRatio: number): string | null {
  const minParty = Math.ceil(table.seats * minFillRatio);
  const eligible = candidates.filter(
    (c) =>
      c.status === 'WAITING' &&
      c.partySize <= table.seats &&
      c.partySize >= minParty &&
      (c.areaId === null || c.areaId === table.areaId),
  );
  if (eligible.length === 0) return null;
  const exact = (c: MatchCandidate) => (c.areaId === table.areaId ? 0 : 1);
  eligible.sort(
    (a, b) =>
      exact(a) - exact(b) || a.createdAt.getTime() - b.createdAt.getTime() || b.partySize - a.partySize,
  );
  return eligible[0].id;
}

/** Classifies an inbound WhatsApp text. Case-insensitive, trimmed. */
export function parseReply(text: string): ReplyKeyword {
  const t = (text ?? '').trim().replace(/\s+/g, ' ').toUpperCase();
  if (['5 MIN', '5MIN', '5 MINS', '5MINS', 'LATE', '5'].includes(t)) return 'LATE';
  if (t === 'CANCEL' || t === 'STOP') return 'CANCEL';
  if (t === 'STATUS' || t === 'WHERE' || t === '?') return 'STATUS';
  return 'UNKNOWN';
}
