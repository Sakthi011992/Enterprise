import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { EntitlementService, TenantEntitlements } from '../entitlements/entitlement.service';
import { LimitService } from '../entitlements/limit.service';
import { PublishedPlanRow } from '../entitlements/entitlements.repository';
import { SaasInvoicePdfService } from '../platform/saas-invoice-pdf.service';
import { AlertService } from '../support/alert.service';
import { OutletFeatureDto, PlanRequestDto } from './dto/subscription.dto';
import { SubscriptionRepository } from './subscription.repository';

const money = (v: Prisma.Decimal | null | undefined): string | null => (v === null || v === undefined ? null : v.toFixed(2));
const day = (d: Date): string => d.toISOString().slice(0, 10);

/** Plan keys that make sense as a request target. */
function planByKey(plans: PublishedPlanRow[], key: string): PublishedPlanRow | undefined {
  return plans.find((p) => p.key === key);
}

/** Tenant side of the subscription: the page data, outlet toggles, plan requests, invoices. */
@Injectable()
export class SubscriptionService {
  constructor(
    private repo: SubscriptionRepository,
    private entitlements: EntitlementService,
    private limits: LimitService,
    private audit: AuditTrailService,
    @Optional() private alerts?: AlertService,
    @Optional() private invoicePdf?: SaasInvoicePdfService,
  ) {}

  async overview(auth: AuthUser, outletId?: string) {
    const e = await this.entitlements.forTenant(auth.tenantId);
    const [plans, addons, info, pending] = await Promise.all([
      this.entitlements.publishedPlans(),
      this.repo.addons(),
      this.repo.subscriptionInfo(auth.tenantId),
      this.repo.pendingRequests(auth.tenantId),
    ]);
    const cycle = info?.cycle ?? e.cycle ?? 'MONTHLY';
    const currentPlan = e.plan ? plans.find((p) => p.key === e.plan?.key) : undefined;
    const listPrice = cycle === 'YEARLY' ? currentPlan?.priceYearly : currentPlan?.priceMonthly;
    const price = info?.customPrice ?? listPrice ?? null;
    const renews = info?.currentPeriodEnd ? new Date(info.currentPeriodEnd.getTime() + 86_400_000) : null;
    const ownedAddons = new Map((info?.addons ?? []).map((a) => [a.addon.key, a.quantity] as const));
    const toggles = e.toggles[outletId || auth.outletId] ?? {};

    const limitKeys = Object.keys(e.limits);
    const used = await Promise.all(limitKeys.map((k) => this.limits.used(auth.tenantId, k)));

    return {
      plan: {
        key: e.plan?.key ?? null,
        name: e.plan?.name ?? null,
        version: e.plan?.version ?? null,
        cycle,
        price: money(price),
        renewsOn: renews ? day(renews) : null,
        status: e.status === 'NONE' ? 'ACTIVE' : e.status,
        trialEndsAt: e.trialEndsAt ? e.trialEndsAt.toISOString() : null,
      },
      plans: plans.map((p) => ({
        key: p.key,
        name: p.name,
        version: p.version,
        priceMonthly: money(p.priceMonthly),
        priceYearly: money(p.priceYearly),
        limits: Object.fromEntries(p.limits.map((l) => [l.key, l.value])),
        features: p.features.map((f) => ({ key: f.featureKey, mode: f.mode })),
      })),
      features: e.catalog.map((c) => {
        const includedIn = plans.filter((p) => p.features.some((f) => f.featureKey === c.key && f.mode === 'INCLUDED')).map((p) => p.key);
        return {
          key: c.key,
          name: c.name,
          core: c.core,
          includedIn,
          needs: c.dependsOn,
          status: featureStatus(e, c.key),
          outletEnabled: toggles[c.key] !== false,
        };
      }),
      usage: limitKeys.map((key, i) => ({ key, used: used[i], limit: e.limits[key] })),
      addons: addons.map((a) => ({
        key: a.key,
        name: a.name,
        active: ownedAddons.has(a.key),
        quantity: ownedAddons.get(a.key) ?? 0,
        price: money(cycle === 'YEARLY' ? a.priceYearly : a.priceMonthly),
      })),
      pendingRequests: pending.map((r) => ({ ...r, createdAt: r.createdAt.toISOString() })),
    };
  }

  /**
   * Turns a plan feature on or off at one outlet. Only features the plan allows can be toggled; enabling needs the
   * features it depends on to be on there, disabling is refused while a feature that depends on it is on there.
   */
  async setOutletFeature(dto: OutletFeatureDto, auth: AuthUser) {
    if (!(await this.repo.findActiveOutlet(auth.tenantId, dto.outletId))) throw new NotFoundException('Outlet not found');
    const e = await this.entitlements.forTenant(auth.tenantId);
    const def = e.catalog.find((c) => c.key === dto.featureKey);
    if (!def) throw apiError(400, 'UNKNOWN_FEATURE', 'Unknown feature', { feature: dto.featureKey });
    if (def.core) throw apiError(400, 'FEATURE_CORE', 'Core features cannot be turned off', { feature: def.key });
    if (e.features[def.key] !== true) {
      throw apiError(403, 'FEATURE_NOT_IN_PLAN', 'This feature is not part of your plan.', { feature: def.key });
    }

    const toggles = e.toggles[dto.outletId] ?? {};
    const onHere = (key: string) => e.features[key] === true && toggles[key] !== false;
    if (dto.enabled) {
      const needs = def.dependsOn.filter((k) => !onHere(k));
      if (needs.length > 0) {
        throw apiError(409, 'FEATURE_DEPENDENCY', 'Turn on the features this one needs first.', { feature: def.key, needs });
      }
    } else {
      const dependents = e.catalog.filter((c) => c.dependsOn.includes(def.key) && onHere(c.key)).map((c) => c.key);
      if (dependents.length > 0) {
        throw apiError(409, 'FEATURE_DEPENDENCY', 'Other features depend on this one. Turn them off first.', { feature: def.key, dependents });
      }
    }

    await this.repo.transaction(async (tx) => {
      await this.repo.upsertToggle(tx, auth.tenantId, dto.outletId, dto.featureKey, dto.enabled);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'subscription.outlet_feature',
        entity: 'OutletFeatureToggle',
        entityId: `${dto.outletId}:${dto.featureKey}`,
        metadata: { outletId: dto.outletId, featureKey: dto.featureKey, enabled: dto.enabled },
      });
    });
    this.entitlements.invalidate(auth.tenantId);
    return { outletId: dto.outletId, featureKey: dto.featureKey, enabled: dto.enabled };
  }

  /** An upgrade, add-on or cycle request. The platform approves it later; a P3 alert tells the team. */
  async request(dto: PlanRequestDto, auth: AuthUser) {
    const plans = await this.entitlements.publishedPlans();
    let planKey: string | null = null;
    let addonKey: string | null = null;
    let cycle: 'MONTHLY' | 'YEARLY' | null = null;

    if (dto.kind === 'UPGRADE' || dto.kind === 'DOWNGRADE') {
      if (!dto.planKey || !planByKey(plans, dto.planKey)) throw apiError(400, 'UNKNOWN_PLAN', 'Choose one of the plans on offer', { planKey: dto.planKey ?? null });
      planKey = dto.planKey;
      cycle = dto.cycle ?? null;
    } else if (dto.kind === 'ADD_ADDON' || dto.kind === 'REMOVE_ADDON') {
      const addon = dto.addonKey ? await this.repo.addonByKey(dto.addonKey) : null;
      if (!addon || !addon.isActive) throw apiError(400, 'UNKNOWN_ADDON', 'Choose one of the add-ons on offer', { addonKey: dto.addonKey ?? null });
      addonKey = addon.key;
    } else {
      if (!dto.cycle) throw apiError(400, 'CYCLE_REQUIRED', 'Choose monthly or yearly billing');
      cycle = dto.cycle;
    }

    if (await this.repo.hasPendingRequest(auth.tenantId, { kind: dto.kind, planKey, addonKey, cycle })) {
      throw apiError(409, 'REQUEST_PENDING', 'You already asked for this. The team will get back to you.');
    }

    const row = await this.repo.createRequest({
      tenantId: auth.tenantId,
      kind: dto.kind,
      planKey,
      addonKey,
      cycle,
      note: dto.note ?? null,
      requestedById: auth.userId,
    });

    const tenantName = (await this.repo.tenantName(auth.tenantId)) ?? auth.tenantId;
    const what = planKey ? `${dto.kind} to ${planKey}` : addonKey ? `${dto.kind} ${addonKey}` : `${dto.kind} ${cycle}`;
    await this.alerts?.raise({
      tenantId: auth.tenantId,
      kind: 'PLAN_REQUEST',
      severity: 'P3',
      title: `Plan request from ${tenantName}: ${what}`,
      detail: dto.note ?? undefined,
    });
    return { ...row, createdAt: row.createdAt.toISOString() };
  }

  async invoices(auth: AuthUser) {
    const rows = await this.repo.listInvoices(auth.tenantId);
    return rows.map((r) => ({
      id: r.id,
      number: r.number,
      periodStart: day(r.periodStart),
      periodEnd: day(r.periodEnd),
      subtotal: money(r.subtotal),
      cgst: money(r.cgst),
      sgst: money(r.sgst),
      igst: money(r.igst),
      total: money(r.total),
      status: r.status,
      issuedAt: r.issuedAt.toISOString(),
      dueAt: r.dueAt.toISOString(),
      paidAt: r.paidAt ? r.paidAt.toISOString() : null,
    }));
  }

  /** The invoice PDF is drawn by the platform module's SaasInvoicePdfService; 501 when that module is absent. */
  async invoicePdfFor(id: string, auth: AuthUser): Promise<{ filename: string; body: Buffer }> {
    const invoice = await this.repo.findInvoice(auth.tenantId, id);
    if (!invoice) throw new NotFoundException('Invoice not found');
    if (!this.invoicePdf) throw apiError(501, 'NOT_IMPLEMENTED', 'Invoice PDFs are not available on this server');
    const body = await this.invoicePdf.render(invoice.id);
    return { filename: `${invoice.number.replace(/[^A-Za-z0-9_-]/g, '-')}.pdf`, body };
  }
}

function featureStatus(e: TenantEntitlements, key: string): 'INCLUDED' | 'ADDON_ACTIVE' | 'NOT_IN_PLAN' | 'OVERRIDE' {
  if (e.features[key] !== true) return 'NOT_IN_PLAN';
  const def = e.catalog.find((c) => c.key === key);
  if (def?.core || e.planModes[key] === 'INCLUDED') return 'INCLUDED';
  if (e.addonFeatures.includes(key)) return 'ADDON_ACTIVE';
  return 'OVERRIDE';
}
