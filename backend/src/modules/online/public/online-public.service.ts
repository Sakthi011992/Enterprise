import { Injectable, Logger, Optional } from '@nestjs/common';
import { OnlineChannel, OnlineOrder, Prisma } from '@prisma/client';
import { randomBytes } from 'crypto';
import { apiError } from '../../../common/filters/api-error';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { hashToken } from '../../auth/token.util';
import { CrmHooks } from '../../crm/crm-hooks';
import { GuestNotificationsService } from '../../notifications/guest-notifications.service';
import { normalisePhone } from '../../queue/queue-math';
import { RealtimeService } from '../../realtime/realtime.service';
import { outletEvent } from '../../realtime/realtime.types';
import { OnlineHooks } from '../online-hooks';
import { isOpen, itemRef, OnlineLine, OwnChannelConfig, slotTimes } from '../online-math';
import { reasonInWords } from '../notifier/online-messages';
import { OnlineMessenger } from '../notifier/online-messenger.service';
import { AddressDto, CartItemDto, OtpStartDto, OtpVerifyDto, PlaceOrderDto, QuoteDto } from './dto/online-public.dto';
import {
  asHours,
  buildCatalogue,
  CatalogueItem,
  groupByCategory,
  lineTotal,
  LineErrorCode,
  money,
  quoteCart,
  resolveCart,
  ResolvedLine,
} from './online-menu';
import { OTP_TTL_SEC, OnlineOtpStore } from './online-otp.store';
import { OnlinePublicRepository, OnlineOrderWithEvents, PublicOutlet } from './online-public.repository';
import { OnlineRateLimiter } from './online-rate-limiter';
import { OnlineTokenService } from './online-token.service';

const PLACE_MODES = { PICKUP: ['PAY_AT_PICKUP'], DELIVERY: ['CASH_ON_DELIVERY', 'UPI_ON_DELIVERY'] } as const;

export interface QuoteResult {
  subtotal: string;
  packaging: string;
  deliveryFee: string;
  tax: string;
  total: string;
  errors: string[];
  lineErrors: { index: number; code: LineErrorCode }[];
}

/** What `computeQuote` knows besides the response: the resolved lines the order is built from. */
interface Computed {
  result: QuoteResult;
  lines: ResolvedLine[];
  quote: { subtotal: Prisma.Decimal; packaging: Prisma.Decimal; deliveryFee: Prisma.Decimal; tax: Prisma.Decimal; total: Prisma.Decimal };
}

/**
 * Public own-ordering API (PLAN 2.7). No login: the outlet is found by `Outlet.code` (as system), then the tenant
 * context is set from it. Only the OWN channel of the outlet is served. Customers prove their phone with a WhatsApp
 * code and get a 30 minute order token; the order is re-quoted on the server and refused on any error.
 */
@Injectable()
export class OnlinePublicService {
  private readonly logger = new Logger(OnlinePublicService.name);

  /** Clock; tests replace it. */
  now: () => Date = () => new Date();

  constructor(
    private repo: OnlinePublicRepository,
    private limiter: OnlineRateLimiter,
    private otps: OnlineOtpStore,
    private tokens: OnlineTokenService,
    private messenger: OnlineMessenger,
    private notices: GuestNotificationsService,
    private realtime: RealtimeService,
    private hooks: OnlineHooks,
    @Optional() private crm?: CrmHooks,
  ) {}

  // ---------------------------------------------------------------------------------------------------------
  // GET /public/order/:outletCode
  // ---------------------------------------------------------------------------------------------------------

  async menu(outletCode: string, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    const { outlet, channel } = await this.ownChannel(outletCode);
    const now = this.now();
    const hours = asHours(channel.hours);
    const [data, globalRate] = await Promise.all([this.repo.catalogueData(outlet.id, channel.id), this.repo.globalTaxRate()]);
    const items = buildCatalogue({ ...data, markupPercent: channel.priceMarkupPercent, rounding: channel.priceRounding, globalTaxRate: globalRate });
    return {
      outlet: { name: outlet.name, code: outlet.code, phone: outlet.phone, address: outlet.address, timezone: outlet.timezone },
      open: isOpen(hours, channel.pausedUntil, now, outlet.timezone),
      pickup: channel.pickupEnabled,
      delivery: channel.deliveryEnabled,
      minOrder: money(channel.minOrder),
      deliveryFee: money(channel.deliveryFee),
      freeDeliveryAbove: channel.freeDeliveryAbove ? money(channel.freeDeliveryAbove) : null,
      packaging: money(channel.packagingCharge),
      prepMinutes: channel.prepMinutes,
      deliveryMinutes: channel.deliveryMinutes,
      slots: slotTimes(now, outlet.timezone, channel.prepMinutes, channel.deliveryEnabled ? channel.deliveryMinutes : 0, channel.scheduleDays, hours),
      categories: groupByCategory(items).map((c) => ({
        id: c.id,
        name: c.name,
        items: c.items.map((i) => this.itemShape(i)),
      })),
    };
  }

  private itemShape(i: CatalogueItem) {
    return {
      productId: i.productId,
      name: i.name,
      description: i.description,
      foodType: i.foodType,
      imageUrl: i.imageUrl,
      price: money(i.price),
      variants: i.variants.map((v) => ({ variantId: v.variantId, name: v.name, price: money(v.price) })),
      modifierGroups: i.modifierGroups.map((g) => ({
        id: g.id,
        name: g.name,
        min: g.min,
        max: g.max,
        options: g.options.map((o) => ({ id: o.id, name: o.name, price: money(o.price) })),
      })),
      available: i.available,
    };
  }

  // ---------------------------------------------------------------------------------------------------------
  // POST /public/order/:outletCode/quote
  // ---------------------------------------------------------------------------------------------------------

  async quote(outletCode: string, dto: QuoteDto, ip: string): Promise<QuoteResult> {
    this.limiter.consume('quotePerIp', ip || 'unknown');
    const { outlet, channel } = await this.ownChannel(outletCode);
    return (await this.computeQuote(outlet, channel, dto.mode, dto.pincode ?? null, dto.items)).result;
  }

  private async computeQuote(outlet: PublicOutlet, channel: OnlineChannel, mode: 'PICKUP' | 'DELIVERY', pincode: string | null, items: CartItemDto[]): Promise<Computed> {
    const ids = [...new Set(items.map((i) => i.productId))];
    const [data, globalRate] = await Promise.all([
      ids.length > 0 ? this.repo.catalogueData(outlet.id, channel.id, ids) : Promise.resolve(null),
      this.repo.globalTaxRate(),
    ]);
    const catalogue = data
      ? buildCatalogue({ ...data, markupPercent: channel.priceMarkupPercent, rounding: channel.priceRounding, globalTaxRate: globalRate })
      : [];
    const { lines, lineErrors } = resolveCart(items, catalogue);
    const cq = quoteCart(lines, mode, pincode, this.channelConfig(channel), globalRate);
    const q = cq.quote;
    return {
      lines,
      quote: { subtotal: q.subtotal, packaging: q.packaging, deliveryFee: q.deliveryFee, tax: q.tax, total: q.total },
      result: {
        subtotal: money(q.subtotal),
        packaging: money(q.packaging),
        deliveryFee: money(q.deliveryFee),
        tax: money(q.tax),
        total: money(q.total),
        errors: cq.errors,
        lineErrors,
      },
    };
  }

  private channelConfig(c: OnlineChannel): OwnChannelConfig {
    return {
      pickupEnabled: c.pickupEnabled,
      deliveryEnabled: c.deliveryEnabled,
      deliveryPincodes: c.deliveryPincodes,
      deliveryFee: c.deliveryFee,
      freeDeliveryAbove: c.freeDeliveryAbove,
      minOrder: c.minOrder,
      packagingCharge: c.packagingCharge,
    };
  }

  // ---------------------------------------------------------------------------------------------------------
  // OTP
  // ---------------------------------------------------------------------------------------------------------

  /** POST /public/order/:outletCode/otp/start */
  async otpStart(outletCode: string, dto: OtpStartDto, ip: string): Promise<{ ttlSec: number }> {
    this.limiter.consume('otpStartPerIp', ip || 'unknown');
    const { outlet } = await this.ownChannel(outletCode);
    const phone = this.cleanPhone(dto.phone);
    this.limiter.consume('otpStartPerPhone', hashToken(phone));
    const code = this.otps.issue(outlet.id, phone);
    await this.messenger.sendOtp(outlet.tenantId, phone, { outlet: outlet.name, code });
    return { ttlSec: OTP_TTL_SEC };
  }

  /** POST /public/order/:outletCode/otp/verify */
  async otpVerify(outletCode: string, dto: OtpVerifyDto, ip: string): Promise<{ orderToken: string }> {
    this.limiter.consume('otpVerifyPerIp', ip || 'unknown');
    const outlet = await this.outletOr404(outletCode);
    const phone = this.cleanPhone(dto.phone);
    const check = this.otps.check(outlet.id, phone, dto.code);
    if (check === 'EXPIRED') throw apiError(400, 'OTP_EXPIRED', 'That code has expired. Please ask for a new one.');
    if (check === 'WRONG') throw apiError(400, 'OTP_INVALID', 'That code is not right. Please check it and try again.');
    return { orderToken: this.tokens.sign({ phone, outletId: outlet.id, tenantId: outlet.tenantId }) };
  }

  // ---------------------------------------------------------------------------------------------------------
  // POST /public/order/:outletCode
  // ---------------------------------------------------------------------------------------------------------

  async place(outletCode: string, dto: PlaceOrderDto, authorization: string | undefined, ip: string): Promise<{ publicToken: string; displayNumber: string }> {
    this.limiter.consume('placePerIp', ip || 'unknown');
    const { outlet, channel } = await this.ownChannel(outletCode);

    const claims = this.tokens.verify(bearer(authorization));
    if (!claims || claims.outletId !== outlet.id) {
      throw apiError(401, 'ORDER_TOKEN_INVALID', 'Please verify your phone number again to place the order.');
    }
    const phone = claims.phone;

    const now = this.now();
    const hours = asHours(channel.hours);
    const open = isOpen(hours, channel.pausedUntil, now, outlet.timezone);
    if (!open.open) {
      throw apiError(409, 'ONLINE_ORDERING_CLOSED', 'We are not taking online orders right now.', { reason: open.reason, opensAt: open.opensAt });
    }

    const name = (dto.name ?? '').trim().replace(/\s+/g, ' ');
    if (!name) throw apiError(400, 'NAME_REQUIRED', 'Please enter your name');
    const allowed: readonly string[] = PLACE_MODES[dto.mode];
    if (!allowed.includes(dto.paymentMode)) {
      throw apiError(400, 'PAYMENT_MODE_INVALID', 'That payment option is not available for this order', { allowed });
    }
    const address = dto.mode === 'DELIVERY' ? this.cleanAddress(dto.address) : null;
    this.limiter.consume('placePerPhone', hashToken(phone)); // after the cheap checks, before the database work

    let scheduledFor: Date | null = null;
    if (dto.slot) {
      const at = new Date(dto.slot);
      const slots = slotTimes(now, outlet.timezone, channel.prepMinutes, dto.mode === 'DELIVERY' ? channel.deliveryMinutes : 0, channel.scheduleDays, hours);
      if (Number.isNaN(at.getTime()) || !slots.includes(at.toISOString())) {
        throw apiError(409, 'SLOT_UNAVAILABLE', 'That time is no longer available. Please pick another.');
      }
      scheduledFor = at;
    }

    const computed = await this.computeQuote(outlet, channel, dto.mode, address?.pincode ?? null, dto.items);
    if (computed.result.errors.length > 0 || computed.result.lineErrors.length > 0) {
      throw apiError(409, 'QUOTE_INVALID', 'Your order could not be placed. Please review it and try again.', {
        errors: computed.result.errors,
        lineErrors: computed.result.lineErrors,
        quote: { subtotal: computed.result.subtotal, packaging: computed.result.packaging, deliveryFee: computed.result.deliveryFee, tax: computed.result.tax, total: computed.result.total },
      });
    }

    const consent = dto.marketingConsent === true;
    const note = dto.note?.trim() ? dto.note.trim().slice(0, 300) : null;
    const publicToken = randomBytes(18).toString('base64url');

    const order = await this.repo.transaction(async (tx) => {
      const seq = await this.repo.nextSequence(tx, outlet.tenantId, outlet.id);
      const displayNumber = `W-${String(seq).padStart(4, '0')}`;
      const customer = this.crm ? await this.crm.findOrCreateByPhone(tx, { tenantId: outlet.tenantId, name, phoneE164: phone, source: 'GUEST_QR' }) : null;
      if (customer && consent) await this.repo.grantWhatsappConsent(tx, customer.id, now);

      const created = await this.repo.createOrder(tx, {
        tenantId: outlet.tenantId,
        outletId: outlet.id,
        channelId: channel.id,
        kind: 'OWN',
        externalId: displayNumber,
        displayNumber,
        status: 'PLACED',
        fulfilment: dto.mode,
        deliveredBy: 'SELF',
        paymentMode: dto.paymentMode,
        ecoTax: false,
        customerName: name,
        customerPhone: phone,
        address: address ? { ...address, lat: null, lng: null } : undefined,
        instructions: note,
        scheduledFor,
        lines: toLines(computed.lines) as unknown as Prisma.InputJsonValue,
        needsAttention: false,
        subtotal: computed.quote.subtotal,
        packaging: computed.quote.packaging,
        deliveryFee: computed.quote.deliveryFee,
        tax: computed.quote.tax,
        total: computed.quote.total,
        customerId: customer?.id ?? null,
        publicToken,
      });
      await this.repo.addEvent(tx, { onlineOrderId: created.id, kind: 'PLACED', toStatus: 'PLACED', message: 'Placed on the online ordering page' });
      return created;
    });

    await this.afterPlaced(order);
    return { publicToken, displayNumber: order.displayNumber };
  }

  /** Realtime, the staff notification and auto-accept. None of it can fail the placed order. */
  private async afterPlaced(order: OnlineOrder): Promise<void> {
    try {
      this.realtime.publish([outletEvent(order.outletId, 'online.order', { id: order.id, status: order.status, displayNumber: order.displayNumber, kind: order.kind })]);
      await this.notices.notify({
        tenantId: order.tenantId,
        outletId: order.outletId,
        permissionKey: 'online.orders',
        type: 'online_order',
        title: `New online order ${order.displayNumber}`,
        body: `${order.customerName ?? 'Customer'} · Rs ${money(order.total)}`,
        data: { onlineOrderId: order.id },
      });
    } catch (e) {
      this.logger.warn(`After-place notices for ${order.displayNumber} failed: ${(e as Error).message}`);
    }
    await this.hooks.onPlaced(order.id);
  }

  // ---------------------------------------------------------------------------------------------------------
  // Tracking and cancel
  // ---------------------------------------------------------------------------------------------------------

  /** GET /public/order/s/:publicToken */
  async track(publicToken: string, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    return this.trackShape(await this.orderOr404(publicToken));
  }

  /** POST /public/order/s/:publicToken/cancel. Cancelling twice is fine; only a PLACED order can be cancelled. */
  async cancel(publicToken: string, ip: string) {
    this.limiter.consume('writePerIp', ip || 'unknown');
    const order = await this.orderOr404(publicToken);
    if (order.status === 'CANCELLED' && order.cancelledBy === 'CUSTOMER') return this.trackShape(order);
    if (order.status !== 'PLACED') {
      throw apiError(409, 'ORDER_NOT_CANCELLABLE', 'This order is already being prepared. Please call us to change it.', { status: order.status });
    }
    const at = this.now();
    const changed = await this.repo.transaction(async (tx) => {
      const n = await this.repo.cancelByCustomer(tx, order.id, at);
      if (n === 1) await this.repo.addEvent(tx, { onlineOrderId: order.id, kind: 'STATUS', fromStatus: 'PLACED', toStatus: 'CANCELLED', message: 'Cancelled by the customer' });
      return n;
    });
    const fresh = await this.orderOr404(publicToken);
    if (changed === 0) {
      throw apiError(409, 'ORDER_NOT_CANCELLABLE', 'This order is already being prepared. Please call us to change it.', { status: fresh.status });
    }
    this.realtime.publish([outletEvent(fresh.outletId, 'online.order', { id: fresh.id, status: fresh.status, displayNumber: fresh.displayNumber, kind: fresh.kind })]);
    await this.hooks.notify(fresh, 'CANCELLED');
    return this.trackShape(fresh);
  }

  private async trackShape(order: OnlineOrderWithEvents) {
    const outlet = await this.repo.findOutlet(order.outletId);
    const lines = (Array.isArray(order.lines) ? order.lines : []) as unknown as OnlineLine[];
    const seen = new Set<string>(['PLACED']);
    const timeline: { status: string; at: string }[] = [{ status: 'PLACED', at: order.createdAt.toISOString() }];
    for (const e of order.events) {
      if (e.toStatus && !seen.has(e.toStatus)) {
        seen.add(e.toStatus);
        timeline.push({ status: e.toStatus, at: e.createdAt.toISOString() });
      }
    }
    return {
      displayNumber: order.displayNumber,
      status: order.status,
      fulfilment: order.fulfilment,
      items: lines.map((l) => ({
        name: l.name,
        qty: l.qty,
        unitPrice: l.unitPrice,
        total: l.total,
        modifiers: l.modifiers.map((m) => m.name),
      })),
      totals: {
        subtotal: money(order.subtotal),
        packaging: money(order.packaging),
        deliveryFee: money(order.deliveryFee),
        tax: money(order.tax),
        total: money(order.total),
      },
      paymentMode: order.paymentMode,
      slot: order.scheduledFor ? order.scheduledFor.toISOString() : null,
      readyBy: order.readyBy ? order.readyBy.toISOString() : null,
      rider: order.riderName ? { name: order.riderName } : null,
      outlet: { name: outlet?.name ?? '', phone: outlet?.phone ?? null },
      timeline,
      canCancel: order.status === 'PLACED',
      cancelReason: order.status === 'CANCELLED' ? (order.cancelledBy === 'CUSTOMER' ? 'You cancelled this order.' : `We could not take this order because ${reasonInWords(order.cancelReason)}.`) : null,
    };
  }

  // ---------------------------------------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------------------------------------

  private cleanPhone(raw: string): string {
    const phone = normalisePhone(raw);
    if (!phone) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    return phone;
  }

  private cleanAddress(a: AddressDto | undefined) {
    const line1 = (a?.line1 ?? '').trim();
    const pincode = (a?.pincode ?? '').trim();
    if (!a || !line1) throw apiError(400, 'ADDRESS_REQUIRED', 'Please enter your delivery address');
    if (!/^\d{6}$/.test(pincode)) throw apiError(400, 'PINCODE_INVALID', 'Enter a 6-digit pincode');
    return {
      line1,
      line2: a.line2?.trim() || null,
      landmark: a.landmark?.trim() || null,
      pincode,
      city: a.city?.trim() || null,
    };
  }

  private async outletOr404(code: string): Promise<PublicOutlet> {
    const outlet = await this.repo.findOutletByCode((code ?? '').trim());
    if (!outlet) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    TenantContext.set({ tenantId: outlet.tenantId, outletId: outlet.id });
    return outlet;
  }

  /** The outlet and its enabled OWN channel; anything else is 404 `ONLINE_ORDERING_OFF`. */
  private async ownChannel(code: string): Promise<{ outlet: PublicOutlet; channel: OnlineChannel }> {
    const outlet = await this.outletOr404(code);
    const channel = await this.repo.findOwnChannel(outlet.id);
    if (!channel || !channel.enabled) throw apiError(404, 'ONLINE_ORDERING_OFF', 'Online ordering is not available here. Please call us to order.');
    return { outlet, channel };
  }

  private async orderOr404(publicToken: string): Promise<OnlineOrderWithEvents> {
    const order = await this.repo.findByPublicToken((publicToken ?? '').trim());
    if (!order) throw apiError(404, 'ORDER_NOT_FOUND', 'This order was not found');
    TenantContext.set({ tenantId: order.tenantId, outletId: order.outletId });
    return order;
  }
}

/** "Bearer abc" -> "abc"; anything else -> "". */
function bearer(header: string | undefined): string {
  const m = /^Bearer\s+(.+)$/i.exec((header ?? '').trim());
  return m ? m[1].trim() : '';
}

/** The `OnlineOrder.lines` JSON (PLAN 2.2). `unitPrice` is the item or variant price before modifiers; `total` includes them. */
function toLines(lines: ResolvedLine[]): OnlineLine[] {
  return lines.map((l) => ({
    ref: itemRef(l.productId, l.variantId),
    productId: l.productId,
    variantId: l.variantId,
    name: l.variantName ? `${l.name} (${l.variantName})` : l.name,
    qty: l.qty,
    unitPrice: money(l.unitPrice),
    total: money(lineTotal(l)),
    modifiers: l.modifiers.map((m) => ({ ref: m.id, modifierOptionId: m.id, name: m.name, price: money(m.price), qty: 1 })),
    note: null,
    unmatchedReason: null,
  }));
}
