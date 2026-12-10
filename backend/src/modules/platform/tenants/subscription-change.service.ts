import { Injectable } from '@nestjs/common';
import { Addon, Plan, Prisma } from '@prisma/client';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { InvoiceIssuer } from '../billing/invoice-issuer.service';
import { PlatformHooks } from '../platform-hooks';
import {
  addonsPrice,
  CycleName,
  money,
  periodDays,
  planPrice,
  planRank,
  subscriptionPrice,
} from '../platform-math';
import { subscriptionView } from '../platform-views';
import { InvoiceLine, invoiceLines, periodFor, proration } from '../../saas/saas-math';
import { TenantNotifier } from './tenant-notifier.service';
import { SubscriptionRow, TenantsRepository } from './tenants.repository';

export interface ChangeInput {
  planKey?: string;
  cycle?: CycleName;
  /** undefined = unchanged, null = clear. */
  customPrice?: number | null;
  addons?: { key: string; quantity: number }[];
  effective: 'NOW' | 'RENEWAL';
  couponCode?: string;
}

export interface ChangeActor {
  id: string | null;
  ip?: string;
}

type NumLike = Prisma.Decimal | number | string;

/** The subscription as it will be after the immediate part of a change, enough to price it. */
interface AfterSub {
  plan: Plan;
  cycle: CycleName;
  customPrice: NumLike | null;
  addons: { quantity: number; addon: Addon }[];
}

/**
 * Applies a subscription change (platform PATCH and approved plan requests):
 * - upgrades (and add-on additions) apply now with a proration invoice (the old plan's credit is a line of its own);
 * - downgrades, new cycles and `effective: 'RENEWAL'` set `pendingPlanId` / `pendingCycle`, applied by the billing job;
 * - a TRIAL given `effective: 'NOW'` plus a `cycle` converts to paid: ACTIVE from today with the first invoice;
 * - customPrice and the coupon apply at once (the coupon discounts the next renewal).
 * Add-ons always change immediately (there is nowhere to store a pending add-on): removals without refund, additions
 * charged by proration, or from the next renewal when `effective` is RENEWAL.
 */
@Injectable()
export class SubscriptionChangeService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: TenantsRepository,
    private issuer: InvoiceIssuer,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  async apply(tenantId: string, input: ChangeInput, actor: ChangeActor) {
    const sub = await this.repo.subscriptionFor(tenantId);
    if (!sub) throw apiError(404, 'SUBSCRIPTION_NOT_FOUND', 'This tenant has no subscription');
    if (sub.status === 'CANCELLED') throw apiError(409, 'SUBSCRIPTION_CANCELLED', 'The subscription is cancelled');

    const now = this.clock();
    const today = businessDateFor(now, 'Asia/Kolkata', '00:00');
    const isTrial = sub.status === 'TRIAL';

    const target = input.planKey ? await this.repo.findPlanByKeyLatestPublished(input.planKey) : null;
    if (input.planKey && !target) throw apiError(400, 'PLAN_NOT_FOUND', 'No published plan with this key', { planKey: input.planKey });

    const coupon = input.couponCode ? await this.repo.findCouponByCode(input.couponCode.trim().toUpperCase()) : null;
    if (input.couponCode && (!coupon || !coupon.isActive || (coupon.validUntil && coupon.validUntil.getTime() < now.getTime()))) {
      throw apiError(400, 'COUPON_INVALID', 'This coupon is unknown, inactive or expired', { code: input.couponCode });
    }

    const wantedAddons = input.addons ? await this.resolveAddons(input.addons) : null;

    const convert = isTrial && input.effective === 'NOW' && input.cycle !== undefined;
    const targetIsNew = !!target && target.id !== sub.planId;
    const rankDelta = target ? planRank(target.priceMonthly) - planRank(sub.plan.priceMonthly) : 0;
    const isUpgrade = targetIsNew && rankDelta > 0;
    const isDowngrade = targetIsNew && rankDelta < 0;
    // A plan switch applies now when it is not a downgrade (or the tenant is still on trial, nothing is billed yet).
    const planNow = targetIsNew && input.effective === 'NOW' && (!isDowngrade || isTrial);
    const planLater = targetIsNew && !planNow;
    const newCycle: CycleName = input.cycle ?? sub.cycle;
    const cycleNow = newCycle !== sub.cycle && isTrial;
    const cycleLater = newCycle !== sub.cycle && !isTrial;

    const update: Prisma.SubscriptionUncheckedUpdateInput = {};
    const oldPrice = subscriptionPrice(sub);

    // Pending changes.
    if (planLater && target) {
      update.pendingPlanId = target.id;
      update.pendingCycle = cycleLater ? newCycle : null;
    } else if (cycleLater) {
      update.pendingCycle = newCycle;
    }
    if (planNow && target) {
      update.planId = target.id;
      update.pendingPlanId = null;
      if (input.customPrice === undefined) update.customPrice = null;
    }
    if (cycleNow) update.cycle = newCycle;
    if (input.customPrice !== undefined) update.customPrice = input.customPrice;
    if (coupon) {
      update.couponId = coupon.id;
      update.couponCyclesLeft = coupon.cycles;
    }

    // The subscription as it will be after the immediate part, to price the proration or the first invoice.
    const after: AfterSub = {
      plan: planNow && target ? target : sub.plan,
      cycle: cycleNow ? newCycle : sub.cycle,
      customPrice: input.customPrice !== undefined ? input.customPrice : planNow ? null : sub.customPrice,
      addons: wantedAddons ? wantedAddons.map((a) => ({ quantity: a.quantity, addon: a.addon })) : sub.addons,
    };

    const addedAddons = !!wantedAddons && addonsPrice(after.addons, after.cycle).gt(addonsPrice(sub.addons, sub.cycle));
    const profile = await this.repo.profileFor(tenantId);

    let invoiceLinesOut: InvoiceLine[] = [];
    let invoicePeriod: { start: string; end: string } | null = null;

    if (convert) {
      const cycle = after.cycle;
      const period = periodFor(cycle, today);
      update.status = 'ACTIVE';
      update.statusChangedAt = now;
      update.trialEndsAt = null;
      update.currentPeriodStart = toDateOnly(period.start);
      update.currentPeriodEnd = toDateOnly(period.end);
      const useCoupon = coupon ?? (sub.couponId && (sub.couponCyclesLeft ?? 0) > 0 ? await this.couponById(sub.couponId) : null);
      invoiceLinesOut = invoiceLines(
        { name: after.plan.name, price: planPrice(after, cycle) },
        after.addons.map((a) => ({ name: a.addon.name, price: cycle === 'YEARLY' ? a.addon.priceYearly : a.addon.priceMonthly, quantity: a.quantity })),
        useCoupon ? { code: useCoupon.code, percentOff: useCoupon.percentOff, amountOff: useCoupon.amountOff } : null,
        cycle,
      );
      invoicePeriod = period;
      if (useCoupon) {
        const left = (coupon ? coupon.cycles : (sub.couponCyclesLeft ?? 0)) - 1;
        update.couponCyclesLeft = Math.max(0, left);
        if (left <= 0) update.couponId = null;
      }
    } else if (!isTrial && input.effective === 'NOW' && (planNow || addedAddons) && sub.status !== 'SUSPENDED') {
      const newPrice = subscriptionPrice(after);
      const p = proration(oldPrice, newPrice, sub.currentPeriodStart, sub.currentPeriodEnd, today);
      const startIso = sub.currentPeriodStart.toISOString().slice(0, 10);
      const endIso = sub.currentPeriodEnd.toISOString().slice(0, 10);
      const days = periodDays(startIso, endIso, today);
      if (p.net.gt(0)) {
        const label = (name: string) => `${name}, ${days.left} of ${days.total} days`;
        invoiceLinesOut = [
          { kind: 'PRORATION_CREDIT', description: `Credit: ${label(sub.plan.name + (sub.addons.length ? ' + add-ons' : ''))}`, amount: p.credit.neg() },
          { kind: 'PRORATION_CHARGE', description: `Upgrade: ${label(after.plan.name + (after.addons.length ? ' + add-ons' : ''))}`, amount: p.charge },
        ];
        invoicePeriod = { start: today, end: endIso };
      }
    }

    const hasChange = Object.keys(update).length > 0 || wantedAddons !== null;
    if (!hasChange) return { subscription: await this.view(tenantId), invoice: null };

    const invoice = await this.repo.transaction(async (tx) => {
      if (Object.keys(update).length > 0) await this.repo.updateSubscription(tx, sub.id, update);
      if (wantedAddons) await this.repo.replaceAddons(tx, sub.id, wantedAddons.map((a) => ({ addonId: a.addon.id, quantity: a.quantity })));
      if (invoicePeriod && invoiceLinesOut.length > 0) {
        return this.issuer.issue(tx, {
          tenantId,
          periodStart: toDateOnly(invoicePeriod.start),
          periodEnd: toDateOnly(invoicePeriod.end),
          lines: invoiceLinesOut,
          issuedAt: now,
          tenantStateCode: profile?.stateCode ?? null,
          tenantGstin: profile?.gstin ?? null,
        });
      }
      return null;
    });

    await this.hooks.invalidate(tenantId);
    await this.audit.log({
      platformUserId: actor.id,
      tenantId,
      action: convert ? 'TRIAL_CONVERTED' : 'SUBSCRIPTION_CHANGED',
      entity: 'Subscription',
      entityId: sub.id,
      ip: actor.ip,
      metadata: {
        from: { plan: sub.plan.key, version: sub.plan.version, cycle: sub.cycle, price: money(oldPrice) },
        input: { ...input },
        applied: Object.keys(update),
        addons: wantedAddons ? wantedAddons.map((a) => `${a.addon.key}x${a.quantity}`) : undefined,
        invoice: invoice?.number ?? null,
      },
    });

    if (planLater && target) {
      await this.notifier.notify(
        tenantId,
        'Plan change scheduled',
        `Your plan changes to ${target.name} at your next renewal (${sub.currentPeriodEnd.toISOString().slice(0, 10)}).`,
      );
    } else if (planNow && target) {
      await this.notifier.notify(tenantId, 'Plan changed', `Your plan is now ${target.name}.`);
    }
    if (invoice) {
      await this.notifier.notify(tenantId, `Invoice ${invoice.number}`, `A new invoice of ₹${money(invoice.total)} is due on ${invoice.dueAt.toISOString().slice(0, 10)}.`, {
        invoiceId: invoice.id,
      });
    }

    return {
      subscription: await this.view(tenantId),
      invoice: invoice ? { id: invoice.id, number: invoice.number, total: money(invoice.total), dueAt: invoice.dueAt } : null,
    };
  }

  /** Subscription with its pending plan resolved (for responses). */
  async view(tenantId: string) {
    const sub = await this.repo.subscriptionFor(tenantId);
    if (!sub) throw apiError(404, 'SUBSCRIPTION_NOT_FOUND', 'This tenant has no subscription');
    const pending = sub.pendingPlanId ? await this.repo.findPlanById(sub.pendingPlanId) : null;
    return subscriptionView(sub, pending ? { key: pending.key, name: pending.name, version: pending.version } : null);
  }

  private async couponById(id: string) {
    // Coupons are looked up by code elsewhere; the id lookup goes through the same repository for a single fake in specs.
    return this.repo.findCouponById(id);
  }

  private async resolveAddons(wanted: { key: string; quantity: number }[]) {
    const out: { addon: NonNullable<Awaited<ReturnType<TenantsRepository['findAddonByKey']>>>; quantity: number }[] = [];
    const seen = new Set<string>();
    for (const w of wanted) {
      if (seen.has(w.key)) throw apiError(400, 'ADDON_DUPLICATE', 'Each add-on can appear once', { key: w.key });
      seen.add(w.key);
      if (w.quantity <= 0) continue; // quantity 0 removes it
      const addon = await this.repo.findAddonByKey(w.key);
      if (!addon || !addon.isActive) throw apiError(400, 'ADDON_NOT_FOUND', 'Unknown or inactive add-on', { key: w.key });
      if (w.quantity > 1 && !addon.stackable) throw apiError(400, 'ADDON_NOT_STACKABLE', 'This add-on cannot be bought more than once', { key: w.key });
      out.push({ addon, quantity: w.quantity });
    }
    return out;
  }
}

