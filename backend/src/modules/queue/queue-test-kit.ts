/**
 * Shared fakes for the queue specs: an in-memory QueueRepository and small stand-ins for the services the
 * queue calls. Not a spec file; it uses no jest API so the production build can compile it.
 */
import { QueueEntry } from '@prisma/client';
import { DEFAULT_QUEUE_CONFIG, QueueConfigValue } from '../queue-config/queue-config.types';

export const OUTLET = { id: 'o1', tenantId: 't1', name: 'Pegs & Bottles', code: 'PB01', timezone: 'Asia/Kolkata', isActive: true };
export const TODAY = new Date('2026-11-30T00:00:00.000Z');
export const NOW = new Date('2026-11-30T15:30:00.000Z'); // 21:00 in Kolkata, business date 2026-11-30

export const auth: any = {
  userId: 'u1', username: 'kavya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'cashier', role: 'USER',
  permissions: { 'guests.queue': { level: 'EDIT', limit: null } },
};

let seq = 0;
export function entry(over: Partial<QueueEntry> = {}): QueueEntry {
  seq += 1;
  return {
    id: `e${seq}`, tenantId: 't1', outletId: 'o1', businessDate: TODAY, token: `W-${String(seq).padStart(3, '0')}`,
    publicToken: `pub${String(seq).padStart(29, '0')}`, guestName: 'Priya Menon', phoneE164: '+919876543210',
    phoneHash: `hash${seq}`, partySize: 2, areaId: null, notes: null, whatsappConsent: true, source: 'HOST',
    status: 'WAITING', quotedMinutes: 10, callCount: 0, calledAt: null, graceUntil: null, graceExtended: false,
    graceAlertedAt: null, lastReply: null, tableId: null, tabId: null, closedReason: null, seatedAt: null,
    closedAt: null, createdById: 'u1', createdAt: new Date(NOW.getTime() - 10 * 60_000), updatedAt: NOW, ...over,
  } as QueueEntry;
}

export const cfg = (over: Partial<QueueConfigValue> = {}): QueueConfigValue => ({
  ...JSON.parse(JSON.stringify(DEFAULT_QUEUE_CONFIG)),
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

/** Prisma-like unique violation on the token index. */
export const tokenClash = () => Object.assign(new Error('Unique constraint failed'), { code: 'P2002', meta: { target: ['outletId', 'businessDate', 'token'] } });

export class FakeQueueRepo {
  entries: QueueEntry[] = [];
  messages: any[] = [];
  areas = [{ id: 'a-roof', name: 'Rooftop' }, { id: 'a-in', name: 'Indoor' }];
  tables: any[] = [];
  tabs: any[] = [];
  seatings: { partySize: number; seatedAt: Date }[] = [];
  outlet: typeof OUTLET | null = OUTLET;
  /** Number of createEntry calls that fail with a token clash before one succeeds. */
  clashes = 0;
  createCalls = 0;
  blanked: Date | null = null;
  alerted: string[] = [];

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  findOutlet = async () => this.outlet;
  findOutletByCode = async (code: string) => (this.outlet && code === this.outlet.code ? this.outlet : null);
  listAreas = async () => this.areas;
  findArea = async (id: string) => this.areas.find((a) => a.id === id) ?? null;
  areasByIds = async (ids: string[]) => this.areas.filter((a) => ids.includes(a.id));
  tablesByIds = async (ids: string[]) => this.tables.filter((t) => ids.includes(t.id));
  findTableWithArea = async (id: string) => {
    const t = this.tables.find((x) => x.id === id);
    return t ? { mergedIntoId: null, outletId: 'o1', tenantId: 't1', ...t, area: this.areas.find((a) => a.id === t.areaId) } : null;
  };
  freeTables = async () =>
    this.tables.filter((t) => t.status === 'FREE').sort((a, b) => a.name.localeCompare(b.name)).map((t) => ({ ...t, area: this.areas.find((a) => a.id === t.areaId) }));
  findTab = async (id: string) => this.tabs.find((t) => t.id === id) ?? null;
  tabsByIds = async (ids: string[]) => this.tabs.filter((t) => ids.includes(t.id));

  entriesForDate = async () => [...this.entries].sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
  activeEntries = async () => (await this.entriesForDate()).filter((e) => ['WAITING', 'ON_HOLD', 'CALLED'].includes(e.status));
  findEntry = async (id: string, outletId?: string) =>
    this.entries.find((e) => e.id === id && (!outletId || e.outletId === outletId)) ?? null;
  findEntryByPublicToken = async (t: string) => this.entries.find((e) => e.publicToken === t) ?? null;
  findActiveByPhoneHash = async (_o: string, _d: Date, hash: string) =>
    (await this.activeEntries()).find((e) => e.phoneHash === hash) ?? null;
  findActiveByTab = async (tabId: string) => (await this.activeEntries()).find((e) => e.tabId === tabId) ?? null;
  tokensFor = async () => this.entries.map((e) => e.token);
  createEntry = async (_tx: unknown, data: any) => {
    this.createCalls += 1;
    if (this.clashes > 0) {
      this.clashes -= 1;
      throw tokenClash();
    }
    const e = entry({ ...data, id: `new${this.entries.length + 1}`, createdAt: NOW, status: data.status ?? 'WAITING' });
    this.entries.push(e);
    return e;
  };
  updateEntry = async (id: string, data: any) => {
    const e = this.entries.find((x) => x.id === id)!;
    Object.assign(e, data);
    return e;
  };
  transition = async (_tx: unknown, id: string, from: string[], data: any) => {
    const e = this.entries.find((x) => x.id === id);
    if (!e || !from.includes(e.status)) return 0;
    Object.assign(e, data);
    return 1;
  };
  recentSeatings = async () => this.seatings;
  lastMessages = async () => new Map();
  listMessages = async () => this.messages;
  calledEntries = async () => this.entries.filter((e) => e.status === 'CALLED');
  markGraceAlerted = async (id: string, at: Date) => {
    const e = this.entries.find((x) => x.id === id);
    if (!e || e.status !== 'CALLED' || e.graceAlertedAt) return 0;
    e.graceAlertedAt = at;
    this.alerted.push(id);
    return 1;
  };
  extendGrace = async (id: string, until: Date) => {
    const e = this.entries.find((x) => x.id === id);
    if (!e || e.status !== 'CALLED' || e.graceExtended) return 0;
    Object.assign(e, { graceUntil: until, graceExtended: true, graceAlertedAt: null });
    return 1;
  };
  blankOldPhones = async (cutoff: Date) => {
    this.blanked = cutoff;
    return { entries: 0, messages: 0 };
  };
}
