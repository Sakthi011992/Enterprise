import { addonsPrice, money, planPrice, subscriptionPrice } from './platform-math';
import type { SubscriptionRow } from './tenants/tenants.repository';

const dateOnly = (d: Date | null): string | null => (d ? d.toISOString().slice(0, 10) : null);

/** The subscription as the platform API returns it (money as 2 dp strings). */
export function subscriptionView(sub: SubscriptionRow, pendingPlan?: { key: string; name: string; version: number } | null) {
  return {
    id: sub.id,
    tenantId: sub.tenantId,
    plan: { id: sub.plan.id, key: sub.plan.key, name: sub.plan.name, version: sub.plan.version },
    cycle: sub.cycle,
    status: sub.status,
    trialEndsAt: sub.trialEndsAt,
    currentPeriodStart: dateOnly(sub.currentPeriodStart),
    currentPeriodEnd: dateOnly(sub.currentPeriodEnd),
    customPrice: sub.customPrice === null ? null : money(sub.customPrice),
    planPrice: money(planPrice(sub)),
    addonsPrice: money(addonsPrice(sub.addons, sub.cycle)),
    price: money(subscriptionPrice(sub)),
    couponId: sub.couponId,
    couponCyclesLeft: sub.couponCyclesLeft,
    pendingPlanId: sub.pendingPlanId,
    pendingPlan: pendingPlan ?? null,
    pendingCycle: sub.pendingCycle,
    statusChangedAt: sub.statusChangedAt,
    addons: sub.addons.map((a) => ({ key: a.addon.key, name: a.addon.name, quantity: a.quantity })),
  };
}

export function invoiceView(i: {
  id: string;
  tenantId: string;
  number: string;
  periodStart: Date;
  periodEnd: Date;
  lines: unknown;
  subtotal: unknown;
  cgst: unknown;
  sgst: unknown;
  igst: unknown;
  total: unknown;
  status: string;
  issuedAt: Date;
  dueAt: Date;
  paidAt: Date | null;
  paymentRef: string | null;
  paymentMethod: string | null;
}) {
  return {
    id: i.id,
    tenantId: i.tenantId,
    number: i.number,
    periodStart: dateOnly(i.periodStart),
    periodEnd: dateOnly(i.periodEnd),
    lines: i.lines,
    subtotal: money(i.subtotal as string),
    cgst: money(i.cgst as string),
    sgst: money(i.sgst as string),
    igst: money(i.igst as string),
    total: money(i.total as string),
    status: i.status,
    issuedAt: i.issuedAt,
    dueAt: i.dueAt,
    paidAt: i.paidAt,
    paymentRef: i.paymentRef,
    paymentMethod: i.paymentMethod,
  };
}
