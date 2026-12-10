import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { dunningStatus, invoiceLines, invoiceSubtotal, periodFor, trialStatus } from '../../saas/saas-math';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { PlatformHooks } from '../platform-hooks';
import { addDaysIso, money, planPrice } from '../platform-math';
import { TenantNotifier } from '../tenants/tenant-notifier.service';
import { SubscriptionRow, TenantsRepository } from '../tenants/tenants.repository';
import { BillingRepository } from './billing.repository';
import { InvoiceIssuer } from './invoice-issuer.service';
import { STATUS_NOTICE } from './billing.service';

export const BILLING_JOB_INTERVAL_MS = 60 * 60_000;
const MAX_CATCH_UP = 12;
const RENEWABLE = ['ACTIVE', 'PAST_DUE', 'GRACE', 'READ_ONLY'];

export interface BillingPass {
  renewed: number;
  invoices: string[];
  trialsExpired: number;
  statusChanges: { tenantId: string; from: string; to: string }[];
}

/**
 * Hourly billing job (PLAN 2.4). Per subscription: (1) a trial past its end becomes READ_ONLY; (2) a paid subscription
 * whose period ended before today (IST) renews: pending plan/cycle apply, coupon cycles count down, an invoice
 * `SAAS/<FY>/<seq>` due in 7 days is issued (nothing when the price is 0); (3) `dunningStatus` moves the status by days
 * after the oldest unpaid due date, with a notification, and a DUNNING alert at READ_ONLY and SUSPENDED. Specs call
 * `runOnce(now)` with a test clock. Off when NODE_ENV=test.
 */
@Injectable()
export class BillingJob implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(BillingJob.name);
  private timer?: NodeJS.Timeout;
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: BillingRepository,
    private tenants: TenantsRepository,
    private issuer: InvoiceIssuer,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      this.runOnce().catch((e) => this.logger.warn(`Billing job failed: ${(e as Error).message}`));
    }, BILLING_JOB_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  runOnce(now: Date = this.clock()): Promise<BillingPass> {
    return TenantContext.runAsSystem(async () => {
      const out: BillingPass = { renewed: 0, invoices: [], trialsExpired: 0, statusChanges: [] };
      const today = businessDateFor(now, 'Asia/Kolkata', '00:00');
      for (const first of await this.tenants.subscriptions()) {
        try {
          let sub: SubscriptionRow | null = first;
          if (sub.status === 'CANCELLED') continue;
          if (sub.status === 'TRIAL') {
            if (trialStatus(sub.trialEndsAt, now) === 'READ_ONLY') {
              await this.expireTrial(sub, now);
              out.trialsExpired += 1;
              out.statusChanges.push({ tenantId: sub.tenantId, from: 'TRIAL', to: 'READ_ONLY' });
            }
            continue;
          }
          if (RENEWABLE.includes(sub.status) && sub.trialEndsAt === null) {
            for (let i = 0; i < MAX_CATCH_UP && sub; i++) {
              if (today <= sub.currentPeriodEnd.toISOString().slice(0, 10)) break;
              const number = await this.renewOnce(sub, now);
              if (number === undefined) break; // another runner got there first
              out.renewed += 1;
              if (number) out.invoices.push(number);
              sub = await this.tenants.subscriptionFor(sub.tenantId);
            }
          }
          if (sub) {
            const change = await this.dunn(sub, now);
            if (change) out.statusChanges.push(change);
          }
        } catch (err) {
          this.logger.warn(`Billing failed for ${first.tenantId}: ${(err as Error).message}`);
        }
      }
      return out;
    });
  }

  private async expireTrial(sub: SubscriptionRow, now: Date): Promise<void> {
    await this.tenants.transaction((tx) => this.tenants.updateSubscription(tx, sub.id, { status: 'READ_ONLY', statusChangedAt: now }));
    await this.audit.log({ tenantId: sub.tenantId, action: 'TRIAL_EXPIRED', entity: 'Subscription', entityId: sub.id });
    await this.hooks.invalidate(sub.tenantId);
    await this.notifier.notify(sub.tenantId, 'Your trial has ended', 'Choose a plan to keep taking orders. Your data is safe and can be exported.');
  }

  /** One renewal. Returns the invoice number, null when nothing was billed, undefined when the period was already rolled. */
  private async renewOnce(sub: SubscriptionRow, now: Date): Promise<string | null | undefined> {
    const pendingPlan = sub.pendingPlanId ? await this.tenants.findPlanById(sub.pendingPlanId) : null;
    const plan = pendingPlan ?? sub.plan;
    const cycle = sub.pendingCycle ?? sub.cycle;
    const customPrice = pendingPlan ? null : sub.customPrice;
    const start = addDaysIso(sub.currentPeriodEnd.toISOString().slice(0, 10), 1);
    const period = periodFor(cycle, start);

    const coupon = sub.couponId && (sub.couponCyclesLeft ?? 0) > 0 ? await this.tenants.findCouponById(sub.couponId) : null;
    const lines = invoiceLines(
      { name: plan.name, price: planPrice({ cycle, customPrice, plan }, cycle) },
      sub.addons.map((a) => ({ name: a.addon.name, price: cycle === 'YEARLY' ? a.addon.priceYearly : a.addon.priceMonthly, quantity: a.quantity })),
      coupon ? { code: coupon.code, percentOff: coupon.percentOff, amountOff: coupon.amountOff } : null,
      cycle,
    );
    const bill = invoiceSubtotal(lines).gt(0);
    const profile = await this.tenants.profileFor(sub.tenantId);

    const result = await this.tenants.transaction(async (tx) => {
      const rolled = await this.repo.rollPeriod(tx, sub.id, sub.currentPeriodEnd, {
        planId: plan.id,
        cycle,
        customPrice,
        pendingPlanId: null,
        pendingCycle: null,
        currentPeriodStart: toDateOnly(period.start),
        currentPeriodEnd: toDateOnly(period.end),
        ...(coupon ? { couponCyclesLeft: Math.max(0, (sub.couponCyclesLeft ?? 1) - 1), ...((sub.couponCyclesLeft ?? 1) <= 1 ? { couponId: null } : {}) } : {}),
      });
      if (rolled !== 1) return undefined;
      if (!bill) return null;
      const inv = await this.issuer.issue(tx, {
        tenantId: sub.tenantId,
        periodStart: toDateOnly(period.start),
        periodEnd: toDateOnly(period.end),
        lines,
        issuedAt: now,
        tenantStateCode: profile?.stateCode ?? null,
        tenantGstin: profile?.gstin ?? null,
      });
      return inv;
    });
    if (result === undefined) return undefined;
    await this.hooks.invalidate(sub.tenantId);
    if (result === null) return null;
    await this.notifier.notify(sub.tenantId, `Invoice ${result.number}`, `A new invoice of ₹${money(result.total)} is due on ${result.dueAt.toISOString().slice(0, 10)}.`, { invoiceId: result.id });
    return result.number;
  }

  private async dunn(sub: SubscriptionRow, now: Date): Promise<{ tenantId: string; from: string; to: string } | null> {
    if (sub.status === 'TRIAL' || sub.status === 'CANCELLED') return null;
    const oldest = await this.repo.oldestUnpaidDue(sub.tenantId);
    // Without arrears READ_ONLY (expired trial) and SUSPENDED (manual) only leave through a payment, conversion or reactivation.
    if (oldest === null && (sub.status === 'READ_ONLY' || sub.status === 'SUSPENDED')) return null;
    const next = dunningStatus(sub.status, oldest, now);
    if (oldest && oldest.getTime() < now.getTime()) await this.repo.markOverdue(sub.tenantId, now);
    if (next === sub.status) return null;
    await this.tenants.transaction((tx) => this.tenants.updateSubscription(tx, sub.id, { status: next, statusChangedAt: now }));
    await this.hooks.invalidate(sub.tenantId);
    const notice = STATUS_NOTICE[next];
    if (notice) await this.notifier.notify(sub.tenantId, notice.title, notice.body);
    await this.audit.log({ tenantId: sub.tenantId, action: 'DUNNING_STATUS', entity: 'Subscription', entityId: sub.id, metadata: { from: sub.status, to: next } });
    if (next === 'READ_ONLY' || next === 'SUSPENDED') {
      await this.hooks.raiseAlert({
        tenantId: sub.tenantId,
        kind: 'DUNNING',
        severity: next === 'SUSPENDED' ? 'P1' : 'P2',
        title: `Tenant ${next === 'SUSPENDED' ? 'suspended' : 'read-only'} for unpaid invoice`,
        detail: `Subscription ${sub.id} moved ${sub.status} to ${next}.`,
      });
    }
    return { tenantId: sub.tenantId, from: sub.status, to: next };
  }
}
