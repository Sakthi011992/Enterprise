import { Injectable } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { PlatformHooks } from '../platform-hooks';
import { money } from '../platform-math';
import { invoiceView } from '../platform-views';
import { dunningStatus } from '../../saas/saas-math';
import { TenantNotifier } from '../tenants/tenant-notifier.service';
import { TenantsRepository } from '../tenants/tenants.repository';
import { BillingRepository } from './billing.repository';

interface Actor {
  id: string;
  ip?: string;
}

const STATUS_NOTICE: Record<string, { title: string; body: string }> = {
  PAST_DUE: { title: 'Payment overdue', body: 'Your subscription invoice is overdue. Please pay to avoid restrictions.' },
  GRACE: { title: 'Payment overdue: grace period', body: 'Your invoice is still unpaid. Your account will become read-only soon.' },
  READ_ONLY: { title: 'Account is read-only', body: 'Unpaid invoices: new orders are blocked. Open orders can still be settled, the day closed and data exported.' },
  SUSPENDED: { title: 'Account suspended', body: 'Unpaid invoices: only sign-in, the Subscription page, invoices and data export are available. Your data is kept.' },
  ACTIVE: { title: 'Account active', body: 'Thank you. Your account is back to normal.' },
};

/** SaaS invoices: list, record a payment, void; and the status recompute both of them trigger. */
@Injectable()
export class BillingService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: BillingRepository,
    private tenants: TenantsRepository,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  async list(filter: { status?: string; tenantId?: string }) {
    const rows = await this.repo.list(filter);
    const names = new Map((await this.tenants.tenantNames([...new Set(rows.map((r) => r.tenantId))])).map((t) => [t.id, t.name]));
    return rows.map((r) => ({ ...invoiceView(r), tenantName: names.get(r.tenantId) ?? null }));
  }

  async get(id: string) {
    const inv = await this.repo.find(id);
    if (!inv) throw apiError(404, 'INVOICE_NOT_FOUND', 'Invoice not found');
    return invoiceView(inv);
  }

  async recordPayment(id: string, dto: { paidAt: string; method: string; reference: string }, actor: Actor) {
    const inv = await this.repo.find(id);
    if (!inv) throw apiError(404, 'INVOICE_NOT_FOUND', 'Invoice not found');
    const paidAt = new Date(dto.paidAt);
    if (Number.isNaN(paidAt.getTime())) throw apiError(400, 'INVALID_DATE', 'paidAt must be a date');
    const n = await this.repo.markPaid(id, { paidAt, paymentMethod: dto.method, paymentRef: dto.reference.trim(), recordedById: actor.id });
    if (n !== 1) throw apiError(409, 'INVOICE_NOT_PAYABLE', 'Only an unpaid invoice can take a payment', { status: inv.status });
    await this.audit.log({ platformUserId: actor.id, tenantId: inv.tenantId, action: 'INVOICE_PAID', entity: 'SaasInvoice', entityId: id, ip: actor.ip, metadata: { number: inv.number, total: money(inv.total), method: dto.method, reference: dto.reference } });
    await this.notifier.notify(inv.tenantId, `Payment received for ${inv.number}`, `We recorded ₹${money(inv.total)}. Thank you.`, { invoiceId: id });
    await this.recompute(inv.tenantId);
    return this.get(id);
  }

  async voidInvoice(id: string, reason: string, actor: Actor) {
    const inv = await this.repo.find(id);
    if (!inv) throw apiError(404, 'INVOICE_NOT_FOUND', 'Invoice not found');
    if ((await this.repo.markVoid(id)) !== 1) throw apiError(409, 'INVOICE_NOT_VOIDABLE', 'Only an unpaid invoice can be voided', { status: inv.status });
    await this.audit.log({ platformUserId: actor.id, tenantId: inv.tenantId, action: 'INVOICE_VOIDED', entity: 'SaasInvoice', entityId: id, reason, ip: actor.ip, metadata: { number: inv.number } });
    await this.recompute(inv.tenantId);
    return this.get(id);
  }

  /** Re-derives the subscription status from the oldest unpaid invoice (after a payment or a void). */
  async recompute(tenantId: string): Promise<void> {
    const sub = await this.tenants.subscriptionFor(tenantId);
    if (!sub || sub.status === 'TRIAL' || sub.status === 'CANCELLED') return;
    const now = this.clock();
    const next = dunningStatus(sub.status, await this.repo.oldestUnpaidDue(tenantId), now);
    if (next === sub.status) return;
    await this.tenants.transaction((tx) => this.tenants.updateSubscription(tx, sub.id, { status: next, statusChangedAt: now }));
    await this.hooks.invalidate(tenantId);
    const notice = STATUS_NOTICE[next];
    if (notice) await this.notifier.notify(tenantId, notice.title, notice.body);
  }
}
export { STATUS_NOTICE };
