import { Prisma } from '@prisma/client';
import { PlatformRider } from '../online-hooks';

/**
 * UrbanPiper payloads (public docs), parsed tolerantly: every field is optional, numbers may arrive as strings, and
 * nothing here throws. The raw interfaces describe what we read; the `parse*` functions return normalised values.
 */

// ---- raw shapes (what UrbanPiper sends; all optional) ------------------------------------------------------------

export interface UpCharge {
  title?: string;
  value?: number | string;
}
export interface UpOption {
  merchant_id?: string | number;
  title?: string;
  price?: number | string;
  quantity?: number | string;
}
export interface UpItem {
  merchant_id?: string | number;
  title?: string;
  quantity?: number | string;
  price?: number | string;
  total?: number | string;
  options_to_add?: UpOption[];
  charges?: UpCharge[];
  instructions?: string;
}
export interface UpDiscount {
  is_merchant_discount?: boolean | string;
  value?: number | string;
}
export interface UpExtPlatform {
  name?: string;
  id?: string | number;
  kind?: string;
  delivery_type?: string;
  extras?: { order_otp?: string | number };
  discounts?: UpDiscount[];
}
export interface UpOrderPayload {
  customer?: {
    name?: string;
    phone?: string | number;
    address?: Record<string, unknown>;
  };
  order?: {
    details?: {
      id?: string | number;
      channel?: string;
      order_type?: string;
      ext_platforms?: UpExtPlatform[];
      charges?: UpCharge[];
      instructions?: string;
      delivery_datetime?: string | number;
    };
    items?: UpItem[];
    payment?: unknown[];
    store?: { id?: string | number; merchant_ref_id?: string };
  };
}

// ---- normalised ---------------------------------------------------------------------------------------------------

export type Dec = Prisma.Decimal;

export interface ParsedOption {
  ref: string;
  title: string;
  price: Dec;
  qty: number;
}

export interface ParsedItem {
  ref: string;
  title: string;
  qty: number;
  /** Unit price of the item itself (options are separate). */
  price: Dec;
  options: ParsedOption[];
  note: string | null;
}

export interface ParsedAddress {
  line1: string | null;
  line2: string | null;
  landmark: string | null;
  pincode: string | null;
  city: string | null;
  lat: number | null;
  lng: number | null;
}

export interface ParsedOrder {
  externalId: string;
  platformOrderId: string | null;
  /** Lower-case platform name from `details.channel` / `ext_platforms[0].name`. */
  platformName: string | null;
  storeRef: string | null;
  deliveryType: string | null;
  fulfilment: 'DELIVERY' | 'PICKUP';
  customerName: string | null;
  customerPhone: string | null;
  address: ParsedAddress | null;
  instructions: string | null;
  scheduledFor: Date | null;
  otp: string | null;
  items: ParsedItem[];
  /** Sum of every `charges[].value`, order and item level. */
  packaging: Dec;
  merchantDiscount: Dec;
  platformDiscount: Dec;
}

export interface ParsedStatusChange {
  orderId: string;
  newState: string;
  prevState: string | null;
  storeId: string | null;
  reasonCode: string | null;
  rider: PlatformRider | null;
}

export interface ParsedRiderUpdate {
  orderId: string;
  rider: PlatformRider;
}

export interface ParsedCallback {
  referenceId: string;
  ok: boolean;
  message: string | null;
}

export type BodyKind = 'ORDER' | 'STATUS' | 'RIDER' | 'CALLBACK' | 'UNKNOWN';

// ---- helpers ------------------------------------------------------------------------------------------------------

const ZERO = new Prisma.Decimal(0);

export const asObj = (v: unknown): Record<string, unknown> => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : {});
export const asArr = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);

export function asStr(v: unknown): string | null {
  if (typeof v === 'string') return v.trim() === '' ? null : v.trim();
  if (typeof v === 'number' && Number.isFinite(v)) return String(v);
  return null;
}

export function asDec(v: unknown): Dec {
  if (typeof v === 'number' && Number.isFinite(v)) return new Prisma.Decimal(v);
  if (typeof v === 'string' && /^-?\d+(\.\d+)?$/.test(v.trim())) return new Prisma.Decimal(v.trim());
  return ZERO;
}

function asNum(v: unknown): number | null {
  const n = typeof v === 'string' && v.trim() !== '' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}

const asQty = (v: unknown): number => {
  const n = asNum(v);
  return n === null || n < 1 ? 1 : Math.round(n);
};

const truthy = (v: unknown): boolean => v === true || (typeof v === 'string' && v.toLowerCase() === 'true') || v === 1;

const sumCharges = (v: unknown): Dec => asArr(v).reduce<Dec>((s, c) => s.add(asDec(asObj(c).value)), ZERO);

/** `delivery_datetime` as epoch milliseconds / seconds, or an ISO string. */
export function parseDateTime(v: unknown): Date | null {
  const n = asNum(v);
  let d: Date;
  if (n !== null) d = new Date(n < 1e11 ? n * 1000 : n);
  else if (typeof v === 'string' && v.trim() !== '') d = new Date(v);
  else return null;
  return Number.isNaN(d.getTime()) ? null : d;
}

/** Which kind of event a webhook body is (PLAN 2.4: one URL, discriminated on the body). */
export function classifyBody(body: unknown): BodyKind {
  const b = asObj(body);
  if (Object.keys(asObj(asObj(b.order).details)).length > 0) return 'ORDER';
  if (asStr(b.new_state) !== null) return 'STATUS';
  if ('delivery_info' in b || 'delivery_person_details' in b || 'rider' in b || 'rider_status' in b) return 'RIDER';
  if (asStr(b.reference_id) !== null) return 'CALLBACK';
  return 'UNKNOWN';
}

// ---- order relay --------------------------------------------------------------------------------------------------

export function parseOrderRelay(body: unknown): ParsedOrder | null {
  const root = asObj(body);
  const order = asObj(root.order);
  const details = asObj(order.details);
  const externalId = asStr(details.id);
  if (!externalId) return null;

  const platforms = asArr(details.ext_platforms).map(asObj);
  const first = platforms[0] ?? {};
  const customer = asObj(root.customer);
  const addr = asObj(customer.address);
  const hasAddress = Object.keys(addr).length > 0;

  const items: ParsedItem[] = asArr(order.items).map((raw) => {
    const it = asObj(raw);
    return {
      ref: asStr(it.merchant_id) ?? '',
      title: asStr(it.title) ?? 'Item',
      qty: asQty(it.quantity),
      price: asDec(it.price),
      options: asArr(it.options_to_add).map((o) => {
        const opt = asObj(o);
        return { ref: asStr(opt.merchant_id) ?? '', title: asStr(opt.title) ?? 'Option', price: asDec(opt.price), qty: asQty(opt.quantity) };
      }),
      note: asStr(it.instructions),
    };
  });

  let packaging = sumCharges(details.charges);
  for (const raw of asArr(order.items)) packaging = packaging.add(sumCharges(asObj(raw).charges));

  let merchantDiscount = ZERO;
  let platformDiscount = ZERO;
  for (const p of platforms) {
    for (const d of asArr(p.discounts).map(asObj)) {
      if (truthy(d.is_merchant_discount)) merchantDiscount = merchantDiscount.add(asDec(d.value));
      else platformDiscount = platformDiscount.add(asDec(d.value));
    }
  }

  const orderType = (asStr(details.order_type) ?? '').toLowerCase();
  const platformName = (asStr(details.channel) ?? asStr(first.name) ?? '').toLowerCase() || null;

  return {
    externalId,
    platformOrderId: asStr(first.id),
    platformName,
    storeRef: asStr(asObj(order.store).merchant_ref_id),
    deliveryType: asStr(first.delivery_type)?.toLowerCase() ?? null,
    fulfilment: orderType === 'pickup' ? 'PICKUP' : 'DELIVERY',
    customerName: asStr(customer.name),
    customerPhone: asStr(customer.phone),
    address: hasAddress
      ? {
          line1: asStr(addr.line_1),
          line2: asStr(addr.line_2) ?? asStr(addr.sub_locality),
          landmark: asStr(addr.landmark),
          pincode: asStr(addr.pin),
          city: asStr(addr.city),
          lat: asNum(addr.latitude),
          lng: asNum(addr.longitude),
        }
      : null,
    instructions: asStr(details.instructions),
    scheduledFor: parseDateTime(details.delivery_datetime),
    otp: asStr(asObj(first.extras).order_otp),
    items,
    packaging,
    merchantDiscount,
    platformDiscount,
  };
}

// ---- status, rider, callbacks -------------------------------------------------------------------------------------

function riderFrom(person: unknown, status: string | null): PlatformRider | null {
  const p = asObj(person);
  const name = asStr(p.name);
  const phone = asStr(p.phone) ?? asStr(p.alternate_phone);
  if (!name && !phone && !status) return null;
  return { name, phone, status };
}

export function parseStatusChange(body: unknown): ParsedStatusChange | null {
  const b = asObj(body);
  const orderId = asStr(b.order_id);
  const newState = asStr(b.new_state);
  if (!orderId || !newState) return null;
  const info = asObj(b.additional_info);
  return {
    orderId,
    newState,
    prevState: asStr(b.prev_state),
    storeId: asStr(b.store_id),
    reasonCode: asStr(b.reason_code) ?? asStr(info.reason_code),
    rider: riderFrom(info.delivery_person_details ?? b.delivery_person_details, null),
  };
}

export function parseRiderUpdate(body: unknown): ParsedRiderUpdate | null {
  const b = asObj(body);
  const info = asObj(b.delivery_info);
  const orderId = asStr(b.order_id) ?? asStr(info.order_id) ?? asStr(asObj(asObj(b.order).details).id);
  if (!orderId) return null;
  const status = asStr(info.current_state) ?? asStr(b.rider_status) ?? asStr(b.delivery_status) ?? asStr(b.status);
  const rider = riderFrom(info.delivery_person_details ?? b.delivery_person_details ?? b.rider, status);
  return rider ? { orderId, rider } : null;
}

const FAILED_WORDS = new Set(['failed', 'failure', 'error', 'rejected', 'unsuccessful']);

export function parseCallback(body: unknown): ParsedCallback | null {
  const b = asObj(body);
  const referenceId = asStr(b.reference_id);
  if (!referenceId) return null;
  const messages: string[] = [];
  let ok = true;
  const status = (asStr(b.status) ?? asStr(b.state) ?? '').toLowerCase();
  if (FAILED_WORDS.has(status) || b.success === false) {
    ok = false;
    const m = asStr(b.message) ?? asStr(b.error);
    if (m) messages.push(m);
  }
  for (const e of asArr(b.errors)) {
    ok = false;
    messages.push(typeof e === 'string' ? e : (asStr(asObj(e).message) ?? asStr(asObj(e).error) ?? 'Error'));
  }
  for (const p of asArr(b.platforms).map(asObj)) {
    const ps = (asStr(p.status) ?? '').toLowerCase();
    if (FAILED_WORDS.has(ps) || asArr(p.errors).length > 0) {
      ok = false;
      const m = asStr(p.message) ?? asStr(p.error) ?? (asArr(p.errors).length ? String(asArr(p.errors)[0]) : 'failed');
      messages.push(`${asStr(p.name) ?? 'platform'}: ${m}`);
    }
  }
  return { referenceId, ok, message: messages.length ? messages.join('; ').slice(0, 500) : null };
}
