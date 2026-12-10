import { Injectable } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { LIMIT_KEYS } from '../../saas/saas-catalog';
import { invoiceLines, invoiceSubtotal, periodFor } from '../../saas/saas-math';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { InvoiceIssuer } from '../billing/invoice-issuer.service';
import { PlatformHooks } from '../platform-hooks';
import { isPayingStatus, limitFor, money, monthlyEquivalent, planPrice, slugify, subscriptionPrice } from '../platform-math';
import { invoiceView } from '../platform-views';
import { CreateTenantDto, PutOverridesDto, PutTenantFlagsDto, TenantListQueryDto } from './dto/tenants.dto';
import { SubscriptionChangeService } from './subscription-change.service';
import { TenantBootstrapService } from './tenant-bootstrap.service';
import { TenantNotifier } from './tenant-notifier.service';
import { SubscriptionRow, TenantsRepository } from './tenants.repository';

const DAY_MS = 86_400_000;

type Health = 'OK' | 'ISSUES' | 'INCIDENT';

export interface Actor {
  id: string;
  ip?: string;
}

/** Tenant administration for the platform console. */
@Injectable()
export class TenantsService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: TenantsRepository,
    private bootstrap: TenantBootstrapService,
    private issuer: InvoiceIssuer,
    private changes: SubscriptionChangeService,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  private async healthMaps(now: Date) {
    const [errors, p1] = await Promise.all([this.repo.errorCountsSince(new Date(now.getTime() - 3_600_000)), this.repo.openP1Tenants()]);
    return { errors, p1 };
  }

  private healthOf(tenantId: string, maps: { errors: Map<string, number>; p1: Set<string> }): { health: Health; healthText: string } {
    if (maps.p1.has(tenantId)) return { health: 'INCIDENT', healthText: 'Open P1 incident' };
    const n = maps.errors.get(tenantId) ?? 0;
    if (n > 0) return { health: 'ISSUES', healthText: `${n} error${n === 1 ? '' : 's'} in the last hour` };
    return { health: 'OK', healthText: 'No issues' };
  }

  private mrrOf(sub: SubscriptionRow | undefined): string {
    if (!sub || !isPayingStatus(sub.status)) return money(0);
    const price = subscriptionPrice(sub);
    return price.gt(0) ? money(monthlyEquivalent(sub.cycle, price)) : money(0);
  }

  async list(q: TenantListQueryDto) {
    const now = this.clock();
    const [tenants, subs, profiles, outlets, active, maps] = await Promise.all([
      this.repo.listTenants(q.q?.trim() || undefined),
      this.repo.subscriptions(),
      this.repo.profiles(),
      this.repo.activeOutletCounts(),
      this.repo.lastActive(),
      this.healthMaps(now),
    ]);
    const subBy = new Map(subs.map((s) => [s.tenantId, s]));
    const profBy = new Map(profiles.map((p) => [p.tenantId, p]));

    const data = tenants
      .map((t) => {
        const sub = subBy.get(t.id);
        return {
          id: t.id,
          name: t.name,
          slug: t.slug,
          city: profBy.get(t.id)?.city ?? null,
          plan: sub ? { key: sub.plan.key, name: sub.plan.name, version: sub.plan.version } : null,
          addons: sub ? sub.addons.map((a) => a.addon.key) : [],
          outlets: outlets.get(t.id) ?? 0,
          mrr: this.mrrOf(sub),
          ...this.healthOf(t.id, maps),
          status: sub?.status ?? 'NONE',
          trialDaysLeft: sub?.status === 'TRIAL' && sub.trialEndsAt ? Math.max(0, Math.ceil((sub.trialEndsAt.getTime() - now.getTime()) / DAY_MS)) : null,
          lastActiveAt: active.get(t.id) ?? null,
        };
      })
      .filter((r) => (q.plan ? r.plan?.key === q.plan : true) && (q.status ? r.status === q.status : true));
    return { data, totals: { count: data.length } };
  }

  async get(id: string) {
    const tenant = await this.repo.findTenant(id);
    if (!tenant) throw apiError(404, 'TENANT_NOT_FOUND', 'Tenant not found');
    const now = this.clock();
    const period = businessDateFor(now, 'Asia/Kolkata', '00:00').slice(0, 7);
    const [sub, profile, consent, features, limits, flags, beta, invoices, usage, outlets, maps] = await Promise.all([
      this.repo.subscriptionFor(id),
      this.repo.profileFor(id),
      this.repo.consentFor(id),
      this.repo.featureOverrides(id),
      this.repo.limitOverrides(id),
      this.repo.tenantFlags(id),
      this.repo.isBeta(id),
      this.repo.recentInvoices(id, 12),
      this.repo.usage(id, period),
      this.repo.activeOutletCounts(),
      this.healthMaps(now),
    ]);
    const pending = sub?.pendingPlanId ? await this.repo.findPlanById(sub.pendingPlanId) : null;
    const planLimits = sub ? await this.repo.planLimits(sub.planId) : [];
    const subscription = sub ? await this.changes.view(id) : null;
    const used = new Map(usage.map((u) => [u.key, u.used]));
    return {
      id: tenant.id,
      name: tenant.name,
      slug: tenant.slug,
      isActive: tenant.isActive,
      createdAt: tenant.createdAt,
      city: profile?.city ?? null,
      profile,
      plan: sub ? { key: sub.plan.key, name: sub.plan.name, version: sub.plan.version } : null,
      pendingPlan: pending ? { key: pending.key, name: pending.name, version: pending.version } : null,
      outlets: outlets.get(id) ?? 0,
      mrr: this.mrrOf(sub ?? undefined),
      ...this.healthOf(id, maps),
      status: sub?.status ?? 'NONE',
      subscription,
      overrides: {
        features: features.map((f) => ({ featureKey: f.featureKey, enabled: f.enabled, until: f.until, reason: f.reason })),
        limits: limits.map((l) => ({ key: l.key, value: l.value, reason: l.reason })),
      },
      flags: flags.map((f) => ({ flagKey: f.flagKey, enabled: f.enabled, reason: f.reason })),
      beta,
      consent: consent ? { level: consent.level, fullUntil: consent.fullUntil } : null,
      invoices: invoices.map(invoiceView),
      usage: ['whatsapp_messages', 'ai_credits'].map((key) => ({
        key,
        used: used.get(key) ?? 0,
        limit: sub ? limitFor(key, planLimits, sub.addons.map((a) => ({ quantity: a.quantity, limitDeltas: a.addon.limitDeltas })), limits) : null,
      })),
    };
  }

  /** Creates tenant, outlet, personas, admin (invite link, 72 h), subscription, consent and profile in one transaction. */
  async create(dto: CreateTenantDto, actor: Actor) {
    const now = this.clock();
    const plan = await this.repo.findPlanByKeyLatestPublished(dto.planKey);
    if (!plan) throw apiError(400, 'PLAN_NOT_FOUND', 'No published plan with this key', { planKey: dto.planKey });
    const username = dto.admin.username.trim();
    if (await this.repo.usernameExists(username)) throw apiError(409, 'USERNAME_TAKEN', 'This username is already used', { field: 'admin.username' });
    const email = dto.admin.email?.trim().toLowerCase() || null;
    if (email && (await this.repo.emailExists(email))) throw apiError(409, 'EMAIL_TAKEN', 'This e-mail is already used', { field: 'admin.email' });

    let slug = slugify(dto.name);
    for (let n = 2; await this.repo.slugExists(slug); n++) slug = `${slugify(dto.name)}-${n}`;

    const today = businessDateFor(now, 'Asia/Kolkata', '00:00');
    const trialEndsAt = dto.trialDays > 0 ? new Date(now.getTime() + dto.trialDays * DAY_MS) : null;
    const period = periodFor(dto.cycle, today);
    const invite = this.bootstrap.newInvite(now);
    const data = this.bootstrap.build({
      name: dto.name.trim(),
      slug,
      city: dto.city.trim(),
      stateCode: dto.stateCode,
      gstin: dto.gstin ?? null,
      admin: { name: dto.admin.name.trim(), username, email, phone: dto.admin.phone ?? null },
      outlet: { name: dto.outlet.name.trim(), code: dto.outlet.code.trim(), timezone: dto.outlet.timezone },
    });

    const lines = invoiceLines({ name: plan.name, price: planPrice({ cycle: dto.cycle, customPrice: null, plan }) }, [], null, dto.cycle);

    const result = await this.repo.transaction(async (tx) => {
      const roleId = await this.repo.adminRoleId(tx);
      const ids = await this.repo.createTenantBundle(tx, data, roleId);
      await this.repo.createResetToken(tx, ids.adminUserId, invite.tokenHash, invite.expiresAt);
      await this.repo.createSubscription(tx, {
        tenantId: ids.tenantId,
        planId: plan.id,
        cycle: dto.cycle,
        status: trialEndsAt ? 'TRIAL' : 'ACTIVE',
        trialEndsAt,
        currentPeriodStart: toDateOnly(today),
        currentPeriodEnd: toDateOnly(trialEndsAt ? trialEndsAt.toISOString().slice(0, 10) : period.end),
        statusChangedAt: now,
      });
      let invoice: { id: string; number: string } | null = null;
      if (!trialEndsAt && invoiceSubtotal(lines).gt(0)) {
        const inv = await this.issuer.issue(tx, {
          tenantId: ids.tenantId,
          periodStart: toDateOnly(period.start),
          periodEnd: toDateOnly(period.end),
          lines,
          issuedAt: now,
          tenantStateCode: dto.stateCode,
          tenantGstin: dto.gstin ?? null,
        });
        invoice = { id: inv.id, number: inv.number };
      }
      return { ...ids, invoice };
    });

    await this.hooks.invalidate(result.tenantId);
    await this.audit.log({
      platformUserId: actor.id,
      tenantId: result.tenantId,
      action: 'TENANT_CREATED',
      entity: 'Tenant',
      entityId: result.tenantId,
      ip: actor.ip,
      metadata: { name: dto.name, plan: `${plan.key} v${plan.version}`, cycle: dto.cycle, trialDays: dto.trialDays, invoice: result.invoice?.number ?? null },
    });
    return { tenantId: result.tenantId, outletId: result.outletId, slug, inviteUrl: invite.url, inviteExpiresAt: invite.expiresAt, invoiceNumber: result.invoice?.number ?? null };
  }

  async suspend(id: string, reason: string, actor: Actor) {
    const sub = await this.requireSubscription(id);
    if (sub.status === 'CANCELLED') throw apiError(409, 'SUBSCRIPTION_CANCELLED', 'The subscription is cancelled');
    const now = this.clock();
    await this.repo.transaction((tx) => this.repo.updateSubscription(tx, sub.id, { status: 'SUSPENDED', statusChangedAt: now }));
    await this.hooks.invalidate(id);
    await this.notifier.notify(id, 'Account suspended', 'Your account was suspended by the platform. Sign-in, the Subscription page, invoices and data export still work. Contact support.');
    await this.audit.log({ platformUserId: actor.id, tenantId: id, action: 'TENANT_SUSPENDED', entity: 'Subscription', entityId: sub.id, reason, ip: actor.ip, metadata: { from: sub.status } });
    return this.changes.view(id);
  }

  async reactivate(id: string, reason: string, actor: Actor) {
    const sub = await this.requireSubscription(id);
    if (sub.status === 'CANCELLED') throw apiError(409, 'SUBSCRIPTION_CANCELLED', 'The subscription is cancelled');
    const now = this.clock();
    const status = sub.trialEndsAt && sub.trialEndsAt.getTime() > now.getTime() ? 'TRIAL' : 'ACTIVE';
    await this.repo.transaction((tx) => this.repo.updateSubscription(tx, sub.id, { status, statusChangedAt: now }));
    await this.hooks.invalidate(id);
    await this.notifier.notify(id, 'Account reactivated', 'Your account is active again.');
    await this.audit.log({ platformUserId: actor.id, tenantId: id, action: 'TENANT_REACTIVATED', entity: 'Subscription', entityId: sub.id, reason, ip: actor.ip, metadata: { from: sub.status, to: status } });
    return this.changes.view(id);
  }

  async putOverrides(id: string, dto: PutOverridesDto, actor: Actor) {
    await this.requireTenant(id);
    const known = new Set((await this.repo.allFeatureKeys()).map((f) => f.key));
    for (const f of dto.features) {
      if (!known.has(f.featureKey)) throw apiError(400, 'UNKNOWN_FEATURE', 'Unknown feature', { featureKey: f.featureKey });
    }
    for (const l of dto.limits) {
      if (!(LIMIT_KEYS as readonly string[]).includes(l.key)) throw apiError(400, 'UNKNOWN_LIMIT', 'Unknown limit', { key: l.key });
    }
    const dupes = new Set<string>();
    for (const f of dto.features) {
      if (dupes.has(f.featureKey)) throw apiError(400, 'DUPLICATE_OVERRIDE', 'A feature can have one override', { featureKey: f.featureKey });
      dupes.add(f.featureKey);
    }
    const features = dto.features.map((f) => {
      const until = f.until ? new Date(f.until) : null;
      if (until && Number.isNaN(until.getTime())) throw apiError(400, 'INVALID_DATE', 'until must be a date', { featureKey: f.featureKey });
      return { featureKey: f.featureKey, enabled: f.enabled, until, reason: f.reason, setById: actor.id };
    });
    const limits = dto.limits.map((l) => ({ key: l.key, value: l.value ?? null, reason: l.reason }));
    await this.repo.transaction((tx) => this.repo.replaceOverrides(tx, id, features, limits));
    await this.hooks.invalidate(id);
    await this.audit.log({
      platformUserId: actor.id,
      tenantId: id,
      action: 'TENANT_OVERRIDES_SET',
      entity: 'Tenant',
      entityId: id,
      ip: actor.ip,
      metadata: { features: features.map((f) => `${f.featureKey}=${f.enabled}`), limits: limits.map((l) => `${l.key}=${l.value}`) },
    });
    return { features: features.map((f) => ({ featureKey: f.featureKey, enabled: f.enabled, until: f.until, reason: f.reason })), limits };
  }

  async putFlags(id: string, dto: PutTenantFlagsDto, actor: Actor) {
    await this.requireTenant(id);
    const known = new Set((await this.repo.allFlagKeys()).map((f) => f.key));
    for (const f of dto.flags) {
      if (!known.has(f.flagKey)) throw apiError(400, 'UNKNOWN_FLAG', 'Unknown flag', { flagKey: f.flagKey });
    }
    await this.repo.transaction((tx) =>
      this.repo.setTenantFlags(tx, id, dto.flags.map((f) => ({ flagKey: f.flagKey, enabled: f.enabled ?? null, setById: actor.id })), dto.beta),
    );
    await this.hooks.invalidate(id);
    await this.audit.log({
      platformUserId: actor.id,
      tenantId: id,
      action: 'TENANT_FLAGS_SET',
      entity: 'Tenant',
      entityId: id,
      ip: actor.ip,
      metadata: { flags: dto.flags.map((f) => `${f.flagKey}=${f.enabled ?? 'unset'}`), beta: dto.beta ?? null },
    });
    return { flags: await this.repo.tenantFlags(id), beta: await this.repo.isBeta(id) };
  }

  private async requireTenant(id: string) {
    const t = await this.repo.findTenant(id);
    if (!t) throw apiError(404, 'TENANT_NOT_FOUND', 'Tenant not found');
    return t;
  }

  private async requireSubscription(id: string) {
    await this.requireTenant(id);
    const sub = await this.repo.subscriptionFor(id);
    if (!sub) throw apiError(404, 'SUBSCRIPTION_NOT_FOUND', 'This tenant has no subscription');
    return sub;
  }
}
