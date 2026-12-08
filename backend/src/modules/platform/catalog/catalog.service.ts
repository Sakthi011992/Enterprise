import { Injectable } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';
import { LIMIT_KEYS } from '../../saas/saas-catalog';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { PlatformHooks } from '../platform-hooks';
import { money } from '../platform-math';
import { TenantNotifier } from '../tenants/tenant-notifier.service';
import { CreateCouponDto, PutAddonDto, PutPlanDraftDto } from './dto/catalog.dto';
import { CatalogRepository, PlanRow } from './catalog.repository';

interface Actor {
  id: string;
  ip?: string;
}

const NOTICE_DAYS = 30;

/** Features, plans (draft / publish / versions), add-ons and coupons. */
@Injectable()
export class CatalogService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: CatalogRepository,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  private planView(p: PlanRow, subscribers: number, publishedVersion: number | null) {
    return {
      id: p.id,
      key: p.key,
      version: p.version,
      name: p.name,
      priceMonthly: p.priceMonthly === null ? null : money(p.priceMonthly),
      priceYearly: p.priceYearly === null ? null : money(p.priceYearly),
      isPublic: p.isPublic,
      isDraft: p.publishedAt === null,
      publishedAt: p.publishedAt,
      publishedVersion,
      notes: p.notes,
      subscribers,
      features: p.features.map((f) => ({ key: f.featureKey, mode: f.mode })),
      limits: p.limits.map((l) => ({ key: l.key, value: l.value })),
    };
  }

  async catalog() {
    const [features, plans, addons, counts] = await Promise.all([this.repo.features(), this.repo.allPlans(), this.repo.addons(), this.repo.subscriberCounts()]);
    const byKey = new Map<string, PlanRow[]>();
    for (const p of plans) byKey.set(p.key, [...(byKey.get(p.key) ?? []), p]);
    const out = [...byKey.values()].map((versions) => {
      const latest = versions[0];
      const published = versions.find((v) => v.publishedAt !== null);
      return this.planView(latest, counts.get(latest.id) ?? 0, published?.version ?? null);
    });
    return {
      features,
      plans: out,
      addons: addons.map((a) => ({ ...a, priceMonthly: money(a.priceMonthly), priceYearly: money(a.priceYearly) })),
    };
  }

  async versions(key: string) {
    const [rows, counts] = await Promise.all([this.repo.plansByKey(key), this.repo.subscriberCounts()]);
    if (rows.length === 0) throw apiError(404, 'PLAN_NOT_FOUND', 'Plan not found');
    const published = rows.find((r) => r.publishedAt !== null);
    return rows.map((r) => this.planView(r, counts.get(r.id) ?? 0, published?.version ?? null));
  }

  async putDraft(key: string, dto: PutPlanDraftDto, actor: Actor) {
    const rows = await this.repo.plansByKey(key);
    if (rows.length === 0) throw apiError(404, 'PLAN_NOT_FOUND', 'Plan not found');
    const known = new Set((await this.repo.features()).map((f) => f.key));
    for (const f of dto.features) if (!known.has(f.key)) throw apiError(400, 'UNKNOWN_FEATURE', 'Unknown feature', { key: f.key });
    for (const l of dto.limits) if (!(LIMIT_KEYS as readonly string[]).includes(l.key)) throw apiError(400, 'UNKNOWN_LIMIT', 'Unknown limit', { key: l.key });
    if (new Set(dto.features.map((f) => f.key)).size !== dto.features.length) throw apiError(400, 'DUPLICATE_FEATURE', 'A feature can appear once');
    if (new Set(dto.limits.map((l) => l.key)).size !== dto.limits.length) throw apiError(400, 'DUPLICATE_LIMIT', 'A limit can appear once');

    const data = {
      name: dto.name.trim(),
      priceMonthly: dto.priceMonthly ?? null,
      priceYearly: dto.priceYearly ?? null,
      notes: dto.notes?.trim() || null,
      features: dto.features,
      limits: dto.limits.map((l) => ({ key: l.key, value: l.value ?? null })),
    };
    const draft = rows.find((r) => r.publishedAt === null);
    const version = draft ? draft.version : rows[0].version + 1;
    await this.repo.transaction(async (tx) => {
      if (draft) await this.repo.updateDraft(tx, draft.id, data);
      else await this.repo.createDraft(tx, key, version, data);
    });
    await this.audit.log({ platformUserId: actor.id, action: 'PLAN_DRAFT_SAVED', entity: 'Plan', entityId: key, ip: actor.ip, metadata: { version, priceMonthly: data.priceMonthly, priceYearly: data.priceYearly } });
    return (await this.versions(key))[0];
  }

  /**
   * Publishes the draft as the next version. Subscriptions on older versions of the key keep their version until
   * renewal: `pendingPlanId` is set to the new version (unless they already wait for a different plan) and the tenant
   * gets a 30-day-notice notification.
   */
  async publish(key: string, actor: Actor) {
    const rows = await this.repo.plansByKey(key);
    const draft = rows.find((r) => r.publishedAt === null);
    if (!draft) throw apiError(400, 'NO_DRAFT', 'There is no draft to publish for this plan');
    const now = this.clock();
    const affected = await this.repo.transaction(async (tx) => {
      await this.repo.publish(tx, draft.id, actor.id, now);
      const subs = await this.repo.subscriptionsOnOtherVersions(tx, key, draft.id);
      const notify: typeof subs = [];
      for (const s of subs) {
        if (s.pendingPlanId && s.pendingKey !== key) continue; // already moving to another plan
        await this.repo.setPendingPlan(tx, s.id, draft.id);
        notify.push(s);
      }
      return notify;
    });
    for (const s of affected) {
      await this.notifier.notify(
        s.tenantId,
        `${draft.name} plan update`,
        `The ${draft.name} plan has changed (version ${draft.version}). You keep your current terms until your renewal on ${s.currentPeriodEnd.toISOString().slice(0, 10)}, with at least ${NOTICE_DAYS} days notice.`,
        { planKey: key, version: draft.version },
      );
    }
    await this.hooks.invalidate();
    await this.audit.log({ platformUserId: actor.id, action: 'PLAN_PUBLISHED', entity: 'Plan', entityId: draft.id, ip: actor.ip, metadata: { key, version: draft.version, affectedSubscriptions: affected.length } });
    const view = (await this.versions(key))[0];
    return { plan: view, version: draft.version, affectedSubscriptions: affected.length };
  }

  async putAddon(key: string, dto: PutAddonDto, actor: Actor) {
    const known = new Set((await this.repo.features()).map((f) => f.key));
    for (const k of dto.featureKeys) if (!known.has(k)) throw apiError(400, 'UNKNOWN_FEATURE', 'Unknown feature', { key: k });
    const deltas = dto.limitDeltas ?? null;
    if (deltas) {
      for (const [k, v] of Object.entries(deltas)) {
        if (!(LIMIT_KEYS as readonly string[]).includes(k) || !Number.isInteger(v)) throw apiError(400, 'UNKNOWN_LIMIT', 'limitDeltas needs known limit keys and whole numbers', { key: k });
      }
    }
    const row = await this.repo.upsertAddon(key, {
      name: dto.name.trim(),
      featureKeys: dto.featureKeys,
      limitDeltas: deltas,
      priceMonthly: dto.priceMonthly,
      priceYearly: dto.priceYearly,
      stackable: dto.stackable,
      isActive: dto.isActive ?? true,
    });
    await this.hooks.invalidate();
    await this.audit.log({ platformUserId: actor.id, action: 'ADDON_SAVED', entity: 'Addon', entityId: key, ip: actor.ip, metadata: { priceMonthly: dto.priceMonthly, priceYearly: dto.priceYearly } });
    return { ...row, priceMonthly: money(row.priceMonthly), priceYearly: money(row.priceYearly) };
  }

  async coupons() {
    const rows = await this.repo.coupons();
    return rows.map((c) => ({ ...c, percentOff: c.percentOff === null ? null : money(c.percentOff), amountOff: c.amountOff === null ? null : money(c.amountOff) }));
  }

  async createCoupon(dto: CreateCouponDto, actor: Actor) {
    const hasPct = dto.percentOff !== undefined;
    const hasAmt = dto.amountOff !== undefined;
    if (hasPct === hasAmt) throw apiError(400, 'COUPON_INVALID', 'Give either percentOff or amountOff');
    const code = dto.code.trim().toUpperCase();
    if (await this.repo.findCoupon(code)) throw apiError(409, 'COUPON_EXISTS', 'This coupon code exists');
    const validUntil = dto.validUntil ? new Date(dto.validUntil) : null;
    if (validUntil && Number.isNaN(validUntil.getTime())) throw apiError(400, 'INVALID_DATE', 'validUntil must be a date');
    const row = await this.repo.createCoupon({ code, percentOff: dto.percentOff ?? null, amountOff: dto.amountOff ?? null, cycles: dto.cycles, validUntil, isActive: dto.isActive ?? true });
    await this.audit.log({ platformUserId: actor.id, action: 'COUPON_CREATED', entity: 'Coupon', entityId: row.id, ip: actor.ip, metadata: { code } });
    return row;
  }
}
