/**
 * Shared fakes for the reservation specs: an in-memory ReservationsRepository and OrdersRepository.claimTable.
 * Not a spec file; it uses no jest API so the production build can compile it.
 */
import { DEFAULT_RESERVATION_CONFIG, ReservationConfigValue } from '../reservation-config/reservation-config.types';
import { ReservationRow } from './reservations.types';

export const OUTLET = { id: 'o1', tenantId: 't1', name: 'Pegs & Bottles', code: 'PB01', timezone: 'Asia/Kolkata', isActive: true };
/** Saturday 5 Dec 2026, 19:00 in Kolkata (business date 2026-12-05). */
export const NOW = new Date('2026-12-05T13:30:00.000Z');
export const at = (hhmm: string, date = '2026-12-05'): Date => new Date(`${date}T${hhmm}:00+05:30`);
export const min = (d: Date, m: number): Date => new Date(d.getTime() + m * 60_000);

export const auth: any = {
  userId: 'u1', username: 'host', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'manager', role: 'USER',
  permissions: { reservations: { level: 'EDIT', limit: null } },
};

export const cfg = (over: Partial<ReservationConfigValue> = {}): ReservationConfigValue => ({
  ...JSON.parse(JSON.stringify(DEFAULT_RESERVATION_CONFIG)),
  onlineBooking: true,
  ...over,
});

export const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details, raw: e };
  }
  throw new Error('expected the call to fail');
};

export const AREAS = [{ id: 'a-roof', name: 'Rooftop' }, { id: 'a-in', name: 'Indoor' }];
export const mkTables = () => [
  { id: 'r7', name: 'R7', seats: 6, areaId: 'a-roof', status: 'FREE', isActive: true, outletId: 'o1', mergedIntoId: null },
  { id: 'r8', name: 'R8', seats: 6, areaId: 'a-roof', status: 'FREE', isActive: true, outletId: 'o1', mergedIntoId: null },
  { id: 'r9', name: 'R9', seats: 6, areaId: 'a-roof', status: 'FREE', isActive: true, outletId: 'o1', mergedIntoId: null },
  { id: 'i1', name: 'I1', seats: 4, areaId: 'a-in', status: 'FREE', isActive: true, outletId: 'o1', mergedIntoId: null },
  { id: 'i2', name: 'I2', seats: 2, areaId: 'a-in', status: 'FREE', isActive: true, outletId: 'o1', mergedIntoId: null },
];

let seq = 0;
export function reservation(over: Partial<ReservationRow> & { tableIds?: string[] } = {}): ReservationRow {
  seq += 1;
  const { tableIds, ...rest } = over;
  const startAt = rest.startAt ?? at('21:30');
  return {
    id: `r${seq}`, tenantId: 't1', outletId: 'o1', customerId: null, publicToken: `tok${String(seq).padStart(29, '0')}`,
    guestName: 'Arjun N', phoneE164: '+919800000030', phoneHash: `hash${seq}`, whatsappConsent: true, partySize: 6,
    startAt, endAt: min(startAt, 120), areaId: null, occasion: null, notes: null, status: 'CONFIRMED', source: 'HOST',
    depositStatus: 'NONE', depositAmount: null, depositMethod: null, depositReference: null, depositOrderId: null,
    confirmedAt: NOW, reminderSentAt: null, holdAlertedAt: null, lastReply: null, seatedAt: null, closedAt: null,
    closedReason: null, createdById: 'u1', createdAt: NOW, updatedAt: NOW,
    tables: (tableIds ?? ['r9']).map((tableId) => ({ tableId })), customer: null,
    ...rest,
  } as ReservationRow;
}

const ACTIVE = ['UNCONFIRMED', 'CONFIRMED', 'SEATED'];
const OPEN = ['UNCONFIRMED', 'CONFIRMED'];

export class FakeReservationsRepo {
  reservations: ReservationRow[] = [];
  tables = mkTables();
  areas = AREAS;
  orders: any[] = [];
  messages: any[] = [];
  outlet: typeof OUTLET | null = OUTLET;
  /** Call order of the write steps that matter for the double-booking guard. */
  log: string[] = [];
  /** Open (unsettled) order count returned by countUnsettledOrders. */
  unsettled = 0;
  blocked: string[] = [];

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  findOutlet = async () => this.outlet;
  findOutletByCode = async (code: string) => (this.outlet && code === this.outlet.code ? this.outlet : null);
  listAreas = async () => this.areas;
  findArea = async (id: string) => this.areas.find((a) => a.id === id) ?? null;
  areasByIds = async (ids: string[]) => this.areas.filter((a) => ids.includes(a.id));
  bookableTables = async () => this.tables.filter((t) => t.isActive && !t.mergedIntoId);
  tablesByIds = async (ids: string[]) => this.tables.filter((t) => ids.includes(t.id));
  lockTables = async (_tx: unknown, ids: string[]) => {
    this.log.push(`lock:${[...new Set(ids)].sort().join(',')}`);
  };
  findOrder = async (id: string) => this.orders.find((o) => o.id === id) ?? null;
  findOrderTx = async (_tx: unknown, id: string) => this.orders.find((o) => o.id === id) ?? null;
  countUnsettledOrders = async () => this.unsettled;

  findById = async (id: string, outletId?: string) => this.reservations.find((r) => r.id === id && (!outletId || r.outletId === outletId)) ?? null;
  findByPublicToken = async (t: string) => this.reservations.find((r) => r.publicToken === t) ?? null;
  between = async (outletId: string, from: Date, to: Date, statuses?: string[]) =>
    this.reservations
      .filter((r) => r.outletId === outletId && r.startAt >= from && r.startAt < to && (!statuses?.length || statuses.includes(r.status)))
      .sort((a, b) => a.startAt.getTime() - b.startAt.getTime());
  activeOverlapping = async (outletId: string, start: Date, end: Date, _db?: unknown, excludeId?: string) =>
    this.reservations.filter(
      (r) => r.outletId === outletId && ACTIVE.includes(r.status) && r.startAt < end && r.endAt > start && r.id !== excludeId,
    );
  create = async (_tx: unknown, data: any, tableIds: string[]) => {
    this.log.push('insert');
    const r = reservation({ ...data, id: `new${this.reservations.length + 1}`, tableIds, createdAt: NOW });
    this.reservations.push(r);
    return r;
  };
  update = async (_tx: unknown, id: string, data: any) => {
    const r = this.reservations.find((x) => x.id === id)!;
    Object.assign(r, data);
    return r;
  };
  replaceTables = async (_tx: unknown, id: string, tableIds: string[]) => {
    this.log.push('replaceTables');
    this.reservations.find((x) => x.id === id)!.tables = tableIds.map((tableId) => ({ tableId }));
  };
  transition = async (_tx: unknown, id: string, from: string[], data: any) => {
    const r = this.reservations.find((x) => x.id === id);
    if (!r || !from.includes(r.status)) return 0;
    Object.assign(r, data);
    return 1;
  };
  markDepositPaid = async (_tx: unknown, id: string, d: any) => {
    const r = this.reservations.find((x) => x.id === id);
    if (!r || !['NONE', 'REQUIRED'].includes(r.depositStatus) || !ACTIVE.includes(r.status)) return 0;
    Object.assign(r, { depositStatus: 'PAID', depositAmount: d.amount, depositMethod: d.method, depositReference: d.reference });
    return 1;
  };
  markDepositApplied = async (_tx: unknown, id: string, orderId: string) => {
    const r = this.reservations.find((x) => x.id === id);
    if (!r || r.depositStatus !== 'PAID') return 0;
    Object.assign(r, { depositStatus: 'APPLIED', depositOrderId: orderId });
    return 1;
  };
  findSeatedWithDeposit = async (outletId: string, tableId: string) =>
    this.reservations.find(
      (r) => r.outletId === outletId && r.status === 'SEATED' && r.depositStatus === 'PAID' && r.tables.some((t) => t.tableId === tableId),
    ) ?? null;
  seatedOnTable = async (_tx: unknown, outletId: string, tableId: string) =>
    this.reservations.filter((r) => r.outletId === outletId && r.status === 'SEATED' && r.tables.some((t) => t.tableId === tableId));
  openNeedingTables = async (_tx: unknown, tableIds: string[], excludeId: string, now: Date, until: Date) =>
    this.reservations.filter(
      (r) => r.id !== excludeId && OPEN.includes(r.status) && r.startAt <= until && r.endAt > now && r.tables.some((t) => tableIds.includes(t.tableId)),
    );
  openStartingBefore = async (outletId: string, until: Date, now: Date) =>
    this.reservations.filter((r) => r.outletId === outletId && OPEN.includes(r.status) && r.startAt <= until && r.endAt > now);
  countActiveOnlineByPhone = async (outletId: string, hash: string, now: Date) =>
    this.reservations.filter((r) => r.outletId === outletId && r.phoneHash === hash && r.source === 'ONLINE' && OPEN.includes(r.status) && r.endAt > now).length;
  lastMessages = async () => new Map();
  hasOutMessage = async (id: string, kinds: string[]) => this.messages.some((m) => m.reservationId === id && kinds.includes(m.kind));
  jobCandidates = async (from: Date, to: Date) => this.reservations.filter((r) => OPEN.includes(r.status) && r.startAt >= from && r.startAt <= to);
  markReminderSent = async (_tx: unknown, id: string, at: Date) => {
    const r = this.reservations.find((x) => x.id === id);
    if (!r || r.reminderSentAt || !OPEN.includes(r.status)) return 0;
    r.reminderSentAt = at;
    return 1;
  };
  markHoldAlerted = async (id: string, at: Date) => {
    const r = this.reservations.find((x) => x.id === id);
    if (!r || r.holdAlertedAt || !OPEN.includes(r.status)) return 0;
    r.holdAlertedAt = at;
    return 1;
  };
  setLastReply = async (id: string, lastReply: string) => {
    this.reservations.find((x) => x.id === id)!.lastReply = lastReply;
  };
}

/** OrdersRepository.claimTable over the fake tables. */
export const fakeOrdersRepo = (repo: FakeReservationsRepo) => ({
  claimTable: async (_tx: unknown, id: string, outletId: string, from: string[], to: string) => {
    const t = repo.tables.find((x) => x.id === id && x.outletId === outletId);
    if (!t || !from.includes(t.status)) return 0;
    t.status = to;
    return 1;
  },
});
