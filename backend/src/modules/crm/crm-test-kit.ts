/**
 * Shared fakes for the CRM specs: an in-memory CrmRepository (customers, ledger, orders, payments) and small
 * helpers. Not a spec file; it uses no jest API so the production build can compile it.
 */
import { Prisma } from '@prisma/client';
import { DEFAULT_CRM_CONFIG } from '../crm-config/crm-config.types';
import { hashPhone } from './crm-phone';

export const D = (v: number | string) => new Prisma.Decimal(v);
export const auth: any = { userId: 'u1', username: 'kavya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'cashier', role: 'USER', permissions: {} };

export const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details, raw: e };
  }
  throw new Error('expected the call to fail');
};

let seq = 0;
export function customer(over: Record<string, any> = {}): any {
  seq += 1;
  const phoneE164 = over.phoneE164 === undefined ? `+9198765432${String(seq).padStart(2, '0')}` : over.phoneE164;
  return {
    id: `c${seq}`, tenantId: 't1', name: `Customer ${seq}`, phoneE164, phoneHash: phoneE164 ? hashPhone(phoneE164) : null,
    email: null, birthday: null, notes: null, tierKey: 'MEMBER', pointsBalance: 0, visits: 0, lifetimeSpend: D(0),
    lastVisitAt: null, consentWhatsapp: false, consentSms: false, consentEmail: false, consentUpdatedAt: null,
    source: 'STAFF', erasedAt: null, createdById: null, createdAt: new Date('2026-11-01T00:00:00Z'), updatedAt: new Date(), ...over,
  };
}

export const cfg = () => JSON.parse(JSON.stringify(DEFAULT_CRM_CONFIG)) as typeof DEFAULT_CRM_CONFIG;

/** A line the way the order stores it: lineTotal plus the tax snapshot that carries the liquor flag. */
export const item = (lineTotal: number, isLiquor = false, status = 'SENT') => ({
  lineTotal: D(lineTotal),
  status,
  taxBreakdown: { snapshot: { isLiquor }, components: [] },
});

/** Evaluates the small subset of Prisma `where` shapes CrmService builds. */
function matches(c: any, w: any): boolean {
  if (!w) return true;
  return Object.entries(w).every(([k, v]: [string, any]) => {
    if (k === 'AND') return (v as any[]).every((x) => matches(c, x));
    if (k === 'OR') return (v as any[]).some((x) => matches(c, x));
    if (v === null) return c[k] === null;
    if (typeof v === 'object' && !(v instanceof Date)) {
      if ('contains' in v) return String(c[k] ?? '').toLowerCase().includes(String(v.contains).toLowerCase());
      if ('endsWith' in v) return String(c[k] ?? '').endsWith(v.endsWith);
      if ('in' in v) return v.in.includes(c[k]);
      if ('lte' in v) return c[k] !== null && c[k] <= v.lte;
      if ('not' in v) return c[k] !== v.not;
    }
    return c[k] === v;
  });
}

export class FakeCrmRepo {
  customers: any[] = [];
  ledgerRows: any[] = [];
  orders = new Map<string, any>();
  items = new Map<string, any[]>();
  payments: any[] = [];
  reservations: any[] = [];
  users: any[] = [{ id: 'u1', displayName: 'Kavya', username: 'kavya' }];
  timezone = 'Asia/Kolkata';
  /** When set, the next changeBalance call returns it (simulates losing a race). */
  forceChange: number | null = null;

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  outletTimezone = async () => this.timezone;
  findById = async (id: string) => this.customers.find((c) => c.id === id) ?? null;
  findByPhoneHash = async (h: string) => this.customers.find((c) => c.phoneHash === h) ?? null;
  list = async (where: any, skip: number, take: number): Promise<[any[], number]> => {
    const all = this.customers.filter((c) => matches(c, where)).sort((a, b) => (b.lastVisitAt?.getTime() ?? -1) - (a.lastVisitAt?.getTime() ?? -1));
    return [all.slice(skip, skip + take), all.length];
  };
  birthdayCandidates = async () => this.customers.filter((c) => c.birthday && !c.erasedAt).map((c) => ({ id: c.id, birthday: c.birthday }));

  createCustomer = async (data: any) => {
    if (data.phoneHash && this.customers.some((c) => c.phoneHash === data.phoneHash)) {
      throw Object.assign(new Error('Unique constraint failed'), { code: 'P2002' });
    }
    const c = customer({ ...data, phoneE164: data.phoneE164 ?? null });
    this.customers.push(c);
    return c;
  };
  insertIfAbsent = async (_tx: unknown, data: any) => {
    if (data.phoneHash && this.customers.some((c) => c.phoneHash === data.phoneHash)) return false;
    this.customers.push(customer({ ...data, phoneE164: data.phoneE164 ?? null }));
    return true;
  };
  updateCustomer = async (id: string, data: any) => {
    const c = this.customers.find((x) => x.id === id)!;
    for (const [k, v] of Object.entries<any>(data)) {
      if (v && typeof v === 'object' && 'increment' in v) {
        c[k] = k === 'lifetimeSpend' ? c[k].add(v.increment) : c[k] + v.increment;
      } else c[k] = v;
    }
    return c;
  };
  changeBalance = async (_tx: unknown, id: string, delta: number) => {
    if (this.forceChange !== null) {
      const n = this.forceChange;
      this.forceChange = null;
      return n;
    }
    const c = this.customers.find((x) => x.id === id);
    if (!c || (delta < 0 && c.pointsBalance < -delta)) return 0;
    c.pointsBalance += delta;
    return 1;
  };
  addLedger = async (_tx: unknown, data: any) => {
    const row = { id: `l${this.ledgerRows.length + 1}`, createdAt: new Date(Date.UTC(2026, 10, 30, 12, 0, this.ledgerRows.length)), orderId: null, paymentId: null, reason: null, createdById: null, ...data };
    this.ledgerRows.push(row);
    return row;
  };
  ledger = async (customerId: string) => this.ledgerRows.filter((l) => l.customerId === customerId).reverse();
  ledgerForOrder = async (_tx: unknown, orderId: string) => this.ledgerRows.filter((l) => l.orderId === orderId);
  ledgerForOrders = async (orderIds: string[], customerId: string) =>
    this.ledgerRows.filter((l) => l.customerId === customerId && orderIds.includes(l.orderId) && ['EARN', 'REDEEM'].includes(l.type));
  usersByIds = async (ids: string[]) => this.users.filter((u) => ids.includes(u.id));
  recentVisits = async (customerId: string) => [...this.orders.values()].filter((o) => o.customerId === customerId && ['PAID', 'CLOSED', 'REFUNDED'].includes(o.status));
  upcomingReservations = async (customerId: string) => this.reservations.filter((r) => r.customerId === customerId);
  erase = async (_tx: unknown, id: string, phoneHash: string | null, at: Date) => {
    const c = this.customers.find((x) => x.id === id)!;
    Object.assign(c, { name: 'Erased customer', phoneE164: null, phoneHash: null, email: null, birthday: null, notes: null, consentWhatsapp: false, consentSms: false, consentEmail: false, consentUpdatedAt: at, erasedAt: at });
    for (const r of this.reservations.filter((x) => x.customerId === id || (phoneHash && x.phoneHash === phoneHash))) {
      Object.assign(r, { guestName: 'Erased customer', phoneE164: null, phoneHash: null });
    }
    return c;
  };

  findOrder = async (orderId: string) => this.orders.get(orderId) ?? null;
  setOrderCustomer = async (orderId: string, customerId: string | null) => {
    this.orders.get(orderId)!.customerId = customerId;
  };
  orderItems = async (_tx: unknown, orderId: string) => (this.items.get(orderId) ?? []).filter((i) => i.status !== 'VOIDED');
  loyaltyPaid = async (_tx: unknown, orderId: string) =>
    this.payments.filter((p) => p.orderId === orderId && p.paymentMethod === 'LOYALTY' && p.status === 'PAID' && D(p.amount).greaterThan(0)).reduce((s, p) => s.add(D(p.amount)), D(0));
  paymentsOf = async (orderId: string) => this.payments.filter((p) => p.orderId === orderId);

  /** Sum of the customer's ledger: must always equal `pointsBalance`. */
  ledgerSum = (customerId: string) => this.ledgerRows.filter((l) => l.customerId === customerId).reduce((s, l) => s + l.points, 0);

  addOrder(over: Record<string, any> = {}) {
    const o = { id: `ord${this.orders.size + 1}`, tenantId: 't1', outletId: 'o1', status: 'SENT', customerId: null, grandTotal: D(1000), ...over };
    this.orders.set(o.id, o);
    return o;
  }
}
