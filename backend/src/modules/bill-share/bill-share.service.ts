import { Injectable, Logger } from '@nestjs/common';
import { Prisma, QueueMessage } from '@prisma/client';
import { randomBytes } from 'crypto';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { guestAppLink } from '../../common/helpers/app-links';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { resolveInvoiceHeader } from '../invoice/invoice-header';
import { toOrderView } from '../orders/order-view';
import { OrdersRepository } from '../orders/orders.repository';
import { whatsappIsLive } from '../queue-messaging/providers/message-provider';
import { renderTemplate } from '../queue-messaging/queue-templates';
import { normalisePhone } from '../queue/queue-math';
import { maskPhone } from '../queue/queue-view';
import { BillShareRepository } from './bill-share.repository';
import { SendBillDto } from './dto/bill-share.dto';
import { toPublicBill } from './public-bill.view';

/** The same bill to the same number within this long is a double tap, not a second request. */
export const RESEND_GUARD_MS = 60_000;
/** Each message costs money and reaches a private number, so one bill cannot be sent without end. */
export const MAX_SENDS_PER_BILL = 5;
const TOKEN_RE = /^[0-9a-f]{32}$/;

/** Bill on WhatsApp (Dec 2026): the guest link of a paid bill, sending it, and the page behind the link. */
@Injectable()
export class BillShareService {
  private readonly logger = new Logger(BillShareService.name);

  constructor(
    private repo: BillShareRepository,
    private orders: OrdersRepository,
    private audit: AuditTrailService,
  ) {}

  /** POST /orders/:id/bill-link. Creates the link on first use; also tells the till whether WhatsApp is connected. */
  link(orderId: string, auth: AuthUser) {
    return this.repo.transaction(async (tx) => {
      const bill = await this.shareable(tx, orderId, auth);
      const [last] = await this.repo.billMessages(tx, orderId);
      return {
        live: whatsappIsLive(),
        url: bill.vars.billUrl,
        text: renderTemplate('BILL_SHARED', 'en', bill.vars),
        customerPhoneMasked: maskPhone(bill.customerPhone),
        lastMessage: last ? messageView(last) : null,
      };
    });
  }

  /** POST /orders/:id/whatsapp-bill. Queues the message; the outbox worker sends it within a few seconds. */
  async send(orderId: string, dto: SendBillDto, auth: AuthUser) {
    if (dto.consent !== true) throw apiError(400, 'CONSENT_REQUIRED', 'Confirm that the guest asked for the bill on WhatsApp');
    const typed = dto.phone?.trim();
    const typedE164 = typed ? normalisePhone(typed) : null;
    if (typed && !typedE164) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');

    return this.repo.transaction(async (tx) => {
      const bill = await this.shareable(tx, orderId, auth);
      const toE164 = typedE164 ?? bill.customerPhone;
      if (!toE164) throw apiError(400, 'PHONE_REQUIRED', "Enter the guest's mobile number");

      const sent = await this.repo.billMessages(tx, orderId);
      const recent = sent.find(
        (m) => m.toE164 === toE164 && m.status !== 'FAILED' && Date.now() - m.createdAt.getTime() < RESEND_GUARD_MS,
      );
      if (recent) return { ...messageView(recent), live: whatsappIsLive() };
      // Failed messages cost nothing and must not stop staff from correcting a wrong number.
      if (sent.filter((m) => m.status !== 'FAILED').length >= MAX_SENDS_PER_BILL) {
        throw apiError(429, 'BILL_SEND_LIMIT', `This bill was already sent ${MAX_SENDS_PER_BILL} times`);
      }

      const row = await this.repo.createBillMessage(tx, {
        tenantId: auth.tenantId,
        orderId,
        toE164,
        body: renderTemplate('BILL_SHARED', 'en', bill.vars),
        vars: bill.vars,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'BILL_SHARED',
        entity: 'Order',
        entityId: orderId,
        metadata: { channel: 'WHATSAPP', phone: maskPhone(toE164), invoiceNumber: bill.vars.number },
      });
      this.logger.log(`Bill queued for WhatsApp: order ${orderId}, message ${row.id}`);
      return { ...messageView(row), live: whatsappIsLive() };
    });
  }

  /** GET /public/bills/:publicToken. No login, so the tenant comes from the order behind the token. */
  async publicBill(publicToken: string) {
    const notFound = () => apiError(404, 'BILL_NOT_FOUND', 'This bill link is not valid');
    if (!TOKEN_RE.test(publicToken)) throw notFound();
    return TenantContext.runAsSystem(async () => {
      const invoice = await this.repo.invoiceByToken(publicToken);
      if (!invoice) throw notFound();
      const order = await this.repo.transaction(async (tx) => {
        const bundle = await this.orders.loadBundle(tx, invoice.orderId);
        return bundle ? { bundle, view: toOrderView(bundle, await this.orders.viewContext(tx, bundle)) } : null;
      });
      if (!order) throw notFound();
      const { tenantName, outlet } = await this.repo.seller(order.bundle.order.tenantId, order.bundle.order.outletId);
      return toPublicBill(invoice, order.view, resolveInvoiceHeader(tenantName, outlet));
    });
  }

  /** The order's invoice and message values, or an error saying why this bill cannot be shared. */
  private async shareable(tx: Prisma.TransactionClient, orderId: string, auth: AuthUser) {
    const bundle = await this.orders.loadBundle(tx, orderId);
    const order = bundle?.order;
    if (!order || (order.outletId && order.outletId !== auth.outletId)) throw apiError(404, 'ORDER_NOT_FOUND', 'Order not found');
    // Swiggy / Zomato issue the invoice for their orders; ours would be a second one.
    if (order.source === 'AGGREGATOR' || order.ecoTax) {
      throw apiError(409, 'BILL_NOT_OURS', 'The delivery app sends the bill for this order');
    }
    if (order.status !== 'PAID' && order.status !== 'CLOSED') {
      throw apiError(409, 'BILL_NOT_PAID', 'The bill can be shared once it is paid', { status: order.status });
    }
    const invoice = await this.repo.lockInvoice(tx, orderId);
    if (!invoice) throw apiError(409, 'INVOICE_MISSING', 'This order has no invoice to share');

    let token = invoice.publicToken;
    if (!token) {
      token = randomBytes(16).toString('hex');
      await this.repo.setToken(tx, invoice.id, token);
    }
    return {
      customerPhone: await this.repo.customerPhone(tx, order.customerId),
      vars: {
        outlet: await this.repo.outletName(tx, order.outletId ?? auth.outletId),
        number: invoice.invoiceNumber,
        amount: rupees(invoice.grandTotal),
        billUrl: guestAppLink(`/bill/${token}`),
      },
    };
  }
}

/** "₹1,23,456.50": Indian grouping, always with paise so it matches the bill. */
function rupees(amount: Prisma.Decimal): string {
  return `₹${Number(amount).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

function messageView(m: QueueMessage) {
  return { messageId: m.id, phoneMasked: maskPhone(m.toE164), status: m.status, createdAt: m.createdAt.toISOString() };
}
