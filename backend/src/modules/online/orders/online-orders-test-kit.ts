/**
 * Shared fakes for the online-order lifecycle specs: an in-memory repository (same filters and compare-and-set
 * semantics as the real one, transactions roll back on throw), a fake `ExternalOrderPort`, and small stand-ins
 * for audit, permissions, realtime and hooks. Not a spec file and uses no jest API, so the build can compile it.
 */
import { OnlineChannel, OnlineOrder, OnlineOrderEvent, OnlineOrderStatus, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { OnlineLine } from '../online-math';
import { ExternalOrderInput, ExternalOrderPort, ExternalTender } from './external-order.port';
import { OnlineOrdersRepository, StatusJobPayload } from './online-orders.repository';
import { OnlineOrdersService } from './online-orders.service';

const D = (v: string | number) => new Prisma.Decimal(v);

export const NOW = new Date('2026-12-20T14:00:00.000Z');

export const auth: AuthUser = {
  userId: 'u1', username: 'kavya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'cashier', role: 'USER',
  permissions: { 'online.orders': { level: 'EDIT', limit: null } },
};
export const viewer: AuthUser = { ...auth, userId: 'u2', permissions: { 'online.orders': { level: 'VIEW', limit: null } } };

export const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => { code?: string; details?: unknown } };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details, raw: e };
  }
  throw new Error('expected the call to fail');
};

export function line(over: Partial<OnlineLine> = {}): OnlineLine {
  return {
    ref: 'p-biryani', productId: 'p-biryani', variantId: null, name: 'Chicken Biryani', qty: 2, unitPrice: '420.00', total: '840.00',
    modifiers: [], note: null, unmatchedReason: null, ...over,
  };
}

export function channelRow(over: Partial<OnlineChannel> = {}): OnlineChannel {
  return {
    id: 'ch-swg', tenantId: 't1', outletId: 'o1', kind: 'SWIGGY', provider: 'MOCK', enabled: true, storeRefId: 'MAIN', autoAccept: false,
    autoAcceptUserId: null, acceptWithinSec: 180, prepMinutes: 20, autoReadyOnBump: true, priceMarkupPercent: D(10), priceRounding: 'NEAREST_5',
    hours: null, pausedUntil: null, pickupEnabled: true, deliveryEnabled: false, deliveryPincodes: [], deliveryFee: D(0), freeDeliveryAbove: null,
    minOrder: D(0), packagingCharge: D(0), deliveryMinutes: 30, scheduleDays: 0, lastMenuPublishAt: null, createdAt: NOW, updatedAt: NOW, ...over,
  } as OnlineChannel;
}

let seq = 0;
/** The exit-test Swiggy order: 2 x Biryani 420 + 1 x Paneer 375 = 1,215, packaging 30, discount 50 -> 1,195. */
export function order(over: Partial<OnlineOrder> = {}): OnlineOrder {
  seq += 1;
  return {
    id: `oo${seq}`, tenantId: 't1', outletId: 'o1', channelId: 'ch-swg', kind: 'SWIGGY', externalId: `ext${seq}`, platformOrderId: `plat${seq}`,
    displayNumber: 'SWG-4821', status: 'PLACED', fulfilment: 'DELIVERY', deliveredBy: 'PARTNER', paymentMode: 'PREPAID_PLATFORM', ecoTax: true,
    customerName: 'Anita', customerPhone: '9876543210', address: null, instructions: 'less spicy', scheduledFor: null,
    lines: [
      line(),
      line({ ref: 'p-paneer', productId: 'p-paneer', name: 'Paneer Butter Masala', qty: 1, unitPrice: '375.00', total: '375.00' }),
    ] as unknown as Prisma.JsonValue,
    needsAttention: false, subtotal: D('1215.00'), packaging: D('30.00'), deliveryFee: D(0), discount: D('50.00'), platformDiscount: D(0), tax: D(0),
    total: D('1195.00'), prepMinutes: null, readyBy: null, orderId: null, customerId: null, publicToken: null, otp: '4321', riderName: null,
    riderPhone: null, riderStatus: null, acceptedAt: null, acceptedById: null, readyAt: null, dispatchedAt: null, completedAt: null,
    cancelledAt: null, cancelledBy: null, cancelReason: null, rawPayload: null, createdAt: new Date(NOW.getTime() - 60_000), updatedAt: NOW, ...over,
  } as OnlineOrder;
}

/** An OWN pickup/delivery order (ecoTax false, SELF delivery, cash on delivery). */
export const ownOrder = (over: Partial<OnlineOrder> = {}): OnlineOrder =>
  order({
    kind: 'OWN', channelId: 'ch-own', displayNumber: 'W-0012', ecoTax: false, deliveredBy: 'SELF', paymentMode: 'CASH_ON_DELIVERY',
    packaging: D('20.00'), deliveryFee: D('40.00'), discount: D(0), tax: D('37.00'), total: D('777.00'), otp: null, ...over,
  });

export class FakeRepo {
  orders: OnlineOrder[] = [];
  eventRows: OnlineOrderEvent[] = [];
  jobs: { onlineOrderId: string; tenantId: string; channelId: string; payload: StatusJobPayload }[] = [];
  channels: OnlineChannel[] = [channelRow(), channelRow({ id: 'ch-own', kind: 'OWN', provider: 'NONE', priceMarkupPercent: D(0) })];
  tickets: Record<string, string[]> = {};
  actors: Record<string, { userId: string; username: string; tenantId: string; outletId: string; personaId: string; personaKey: string }> = {
    u1: { userId: 'u1', username: 'kavya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'cashier' },
  };
  products: Record<string, { id: string; name: string; isActive: boolean; liquor: boolean; variants: { id: string; name: string }[] }> = {
    'p-paneer': { id: 'p-paneer', name: 'Paneer Butter Masala', isActive: true, liquor: false, variants: [{ id: 'v-half', name: 'Half' }] },
    'p-whisky': { id: 'p-whisky', name: 'Whisky', isActive: true, liquor: true, variants: [] },
  };
  options: Record<string, string> = { 'opt-1': 'Extra cheese' };
  failClaimOnce = false;

  private n = 0;
  add(o: OnlineOrder): OnlineOrder {
    this.orders.push(o);
    return o;
  }
  get(id: string): OnlineOrder {
    return this.orders.find((o) => o.id === id) as OnlineOrder;
  }
  eventsOf(id: string) {
    return this.eventRows.filter((e) => e.onlineOrderId === id);
  }

  async transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    const snap = { orders: this.orders.map((o) => ({ ...o })), events: [...this.eventRows], jobs: [...this.jobs] };
    try {
      return await fn({} as Prisma.TransactionClient);
    } catch (e) {
      this.orders = snap.orders;
      this.eventRows = snap.events;
      this.jobs = snap.jobs;
      throw e;
    }
  }

  async list(f: { outletId: string; statuses?: OnlineOrderStatus[]; kind?: string; from?: Date; to?: Date; liveOrSince?: Date; take: number }) {
    const live: OnlineOrderStatus[] = ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'];
    return this.orders
      .filter((o) => o.outletId === f.outletId)
      .filter((o) => !f.statuses?.length || f.statuses.includes(o.status))
      .filter((o) => !f.kind || o.kind === f.kind)
      .filter((o) => !f.from || o.createdAt >= f.from)
      .filter((o) => !f.to || o.createdAt < f.to)
      .filter((o) => !f.liveOrSince || live.includes(o.status) || o.createdAt >= f.liveOrSince)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .slice(0, f.take);
  }
  async findInOutlet(id: string, outletId: string) {
    return this.orders.find((o) => o.id === id && o.outletId === outletId) ?? null;
  }
  async findInTx(_tx: unknown, id: string) {
    return this.orders.find((o) => o.id === id) ?? null;
  }
  async findSystem(id: string) {
    return this.orders.find((o) => o.id === id) ?? null;
  }
  async findByPosOrderSystem(orderId: string) {
    return this.orders.find((o) => o.orderId === orderId) ?? null;
  }
  async events(id: string) {
    return this.eventsOf(id);
  }
  async channelsByIds(ids: string[]) {
    return this.channels.filter((c) => ids.includes(c.id));
  }
  async channel(id: string) {
    return this.channels.find((c) => c.id === id) ?? null;
  }
  async placedForAlerts(outletId: string) {
    return this.orders
      .filter((o) => o.outletId === outletId && o.status === 'PLACED')
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime())
      .map((o) => ({ id: o.id, channelId: o.channelId, createdAt: o.createdAt, needsAttention: o.needsAttention }));
  }
  async ticketStatuses(orderId: string) {
    return this.tickets[orderId] ?? [];
  }
  async actorFor(userId: string, outletId: string) {
    const a = this.actors[userId];
    return a && a.outletId === outletId ? a : null;
  }
  async productForMapping(id: string) {
    return this.products[id] ?? null;
  }
  async optionNames(ids: string[]) {
    return new Map(ids.filter((i) => this.options[i]).map((i) => [i, this.options[i]] as [string, string]));
  }
  async claim(_tx: unknown, id: string, from: OnlineOrderStatus[], data: Record<string, unknown>) {
    const o = this.get(id);
    if (this.failClaimOnce) {
      this.failClaimOnce = false;
      return false;
    }
    if (!o || !from.includes(o.status)) return false;
    Object.assign(o, data, { updatedAt: NOW });
    return true;
  }
  async update(_tx: unknown, id: string, data: Record<string, unknown>) {
    const o = this.get(id);
    Object.assign(o, data);
    return o;
  }
  async updateIfStatus(id: string, status: OnlineOrderStatus, data: Record<string, unknown>) {
    const o = this.get(id);
    if (!o || o.status !== status) return false;
    Object.assign(o, data);
    return true;
  }
  async addEvent(_tx: unknown, e: { onlineOrderId: string; kind: string; fromStatus?: string | null; toStatus?: string | null; actorId?: string | null; message?: string | null }) {
    return this.pushEvent(e);
  }
  async addEventNow(e: { onlineOrderId: string; kind: string; actorId?: string | null; message?: string | null }) {
    return this.pushEvent(e);
  }
  private pushEvent(e: { onlineOrderId: string; kind: string; fromStatus?: string | null; toStatus?: string | null; actorId?: string | null; message?: string | null }) {
    this.n += 1;
    const row = { id: `ev${this.n}`, fromStatus: null, toStatus: null, actorId: null, message: null, createdAt: new Date(NOW.getTime() + this.n), ...e } as OnlineOrderEvent;
    this.eventRows.push(row);
    return row;
  }
  async enqueueStatusJob(_tx: unknown, o: { id: string; tenantId: string; channelId: string }, payload: StatusJobPayload) {
    this.jobs.push({ onlineOrderId: o.id, tenantId: o.tenantId, channelId: o.channelId, payload });
  }
}

export class FakePort implements ExternalOrderPort {
  created: ExternalOrderInput[] = [];
  settled: { orderId: string; tender: ExternalTender }[] = [];
  voided: { orderId: string; reason: string }[] = [];
  sent: string[] = [];
  failSend = false;
  failVoid = false;
  async createExternal(_tx: unknown, input: ExternalOrderInput) {
    this.created.push(input);
    return { id: `pos-${this.created.length}` };
  }
  async settleExternal(_tx: unknown, orderId: string, tender: ExternalTender) {
    this.settled.push({ orderId, tender });
  }
  async voidExternal(_tx: unknown, orderId: string, reason: string) {
    if (this.failVoid) throw new Error('ORDER_HAS_PAYMENTS');
    this.voided.push({ orderId, reason });
  }
  async send(orderId: string) {
    if (this.failSend) throw new Error('printer offline');
    this.sent.push(orderId);
  }
}

export class FakeHooks {
  notified: { id: string; event: string }[] = [];
  placed?: (id: string) => Promise<void>;
  ticketsDone?: (id: string) => Promise<void>;
  transitions?: unknown;
  bindOnPlaced(h: (id: string) => Promise<void>) {
    this.placed = h;
  }
  bindOnOrderTicketsDone(h: (id: string) => Promise<void>) {
    this.ticketsDone = h;
  }
  bindTransitions(t: unknown) {
    this.transitions = t;
  }
  async notify(o: OnlineOrder, event: string) {
    this.notified.push({ id: o.id, event });
  }
}

export function build() {
  const repo = new FakeRepo();
  const port = new FakePort();
  const hooks = new FakeHooks();
  const audits: { action: string; actorId: string | null; entityId: string | null }[] = [];
  const published: { event: string; payload: unknown }[] = [];
  const audit = { record: async (_tx: unknown, e: { action: string; actorId: string | null; entityId: string | null }) => void audits.push(e) };
  const permissions = {
    check: (u: AuthUser, key: string, min: string) => {
      const l = u.permissions[key]?.level;
      return min === 'VIEW' ? l === 'VIEW' || l === 'EDIT' : l === 'EDIT';
    },
    forPersona: async () => ({ 'online.orders': { level: 'EDIT', limit: null } }),
  };
  const realtime = { publish: (events: { event: string; payload: unknown }[]) => void events.forEach((e) => published.push(e)) };
  const svc = new OnlineOrdersService(
    repo as unknown as OnlineOrdersRepository,
    port,
    audit as never,
    permissions as never,
    realtime as never,
    hooks as never,
  );
  return { svc, repo, port, hooks, audits, published };
}
