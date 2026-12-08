import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { businessDateFor } from '../../../common/pricing/business-date';
import { PlatformAuditRepository } from '../audit/platform-audit.repository';
import { BillingRepository } from '../billing/billing.repository';
import { PlatformConfig } from '../platform-config';
import { isPayingStatus, money, monthlyEquivalent, monthKeys, mrrHistory, pctChange, subscriptionPrice } from '../platform-math';
import { mrr as sumMrr } from '../../saas/saas-math';
import { TenantsRepository } from '../tenants/tenants.repository';
import { RevenueRepository, RevenueSub } from './revenue.repository';

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const LIVE = (s: string) => s !== 'CANCELLED' && s !== 'SUSPENDED';

/** Revenue and usage metrics for the platform console. Money fields are strings with 2 dp; percentages are numbers. */
@Injectable()
export class RevenueService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: RevenueRepository,
    private billing: BillingRepository,
    private tenants: TenantsRepository,
    private audit: PlatformAuditRepository,
    private config: PlatformConfig,
  ) {}

  /** Add-on revenue per month (monthly equivalent) of one add-on key over live paying subscriptions. */
  private addonRevenue(subs: RevenueSub[], addonKey: string): Prisma.Decimal {
    let total = D(0);
    for (const s of subs) {
      if (!isPayingStatus(s.status)) continue;
      for (const a of s.addons) {
        if (a.addon.key !== addonKey) continue;
        const price = s.cycle === 'YEARLY' ? a.addon.priceYearly : a.addon.priceMonthly;
        total = total.add(monthlyEquivalent(s.cycle, D(price).mul(a.quantity)));
      }
    }
    return total;
  }

  async metrics(months: number) {
    const now = this.clock();
    const today = businessDateFor(now, 'Asia/Kolkata', '00:00');
    const keys = monthKeys(today, Math.min(Math.max(months, 2), 36));
    const monthStart = new Date(`${today.slice(0, 7)}-01T00:00:00.000Z`);
    const period = today.slice(0, 7);

    const [subs, features, overrides, usage, churned, converted, expired, invoices, outlets] = await Promise.all([
      this.repo.subscriptions(),
      this.repo.features(),
      this.repo.featureOverrides(),
      this.repo.usageTotals(period),
      this.repo.cancelledSince(monthStart),
      this.audit.countByAction('TRIAL_CONVERTED'),
      this.audit.countByAction('TRIAL_EXPIRED'),
      this.billing.forMrr(new Date(`${keys[0]}-01T00:00:00.000Z`)),
      this.tenants.activeOutletCounts(),
    ]);

    const payingSubs = subs.filter((s) => isPayingStatus(s.status) && subscriptionPrice(s).gt(0));
    const mrrNow = sumMrr(payingSubs.map((s) => ({ cycle: s.cycle, price: subscriptionPrice(s) })));

    const history = mrrHistory(invoices, keys);
    const series = keys.map((k) => ({ month: k, mrr: k === period ? mrrNow : (history.get(k)?.mrr ?? D(0)) }));
    const prevKey = keys[keys.length - 2];
    const prevMrr = history.get(prevKey)?.mrr ?? D(0);
    const prevPayers = history.get(prevKey)?.payers ?? 0;

    const live = subs.filter((s) => LIVE(s.status));
    const outletsLive = live.reduce((n, s) => n + (outlets.get(s.tenantId) ?? 0), 0);
    const payingAtStart = payingSubs.length + churned;
    const nowMs = now.getTime();

    const featureUse = features.map((f) => {
      let on = 0;
      for (const s of live) {
        const included = f.core || s.plan.features.some((pf) => pf.featureKey === f.key && pf.mode === 'INCLUDED') || s.addons.some((a) => a.addon.featureKeys.includes(f.key));
        const o = overrides.find((x) => x.tenantId === s.tenantId && x.featureKey === f.key && (!x.until || x.until.getTime() > nowMs));
        if (o ? o.enabled : included) on += 1;
      }
      return { key: f.key, name: f.name, sharePct: live.length ? Math.round((on / live.length) * 1000) / 10 : 0 };
    });

    const passThrough = [
      { service: 'WHATSAPP', volume: usage.get('whatsapp_messages') ?? 0, unit: this.config.costPerWhatsapp(), addon: 'whatsapp_pack' },
      { service: 'AI', volume: usage.get('ai_credits') ?? 0, unit: this.config.costPerAiCredit(), addon: 'ai_assistant' },
      { service: 'SMS', volume: 0, unit: this.config.costPerSms(), addon: '' },
    ].map((p) => {
      const cost = D(p.volume).mul(p.unit);
      const billed = p.addon ? this.addonRevenue(subs, p.addon) : D(0);
      return { service: p.service as 'WHATSAPP' | 'AI' | 'SMS', volume: p.volume, cost: money(cost), billed: money(billed), margin: money(billed.sub(cost)) };
    });

    return {
      mrr: money(mrrNow),
      mrrChangePct: pctChange(mrrNow, prevMrr),
      paying: payingSubs.length,
      payingDelta: payingSubs.length - prevPayers,
      trials: subs.filter((s) => s.status === 'TRIAL').length,
      trialConversionPct: converted + expired > 0 ? Math.round((converted / (converted + expired)) * 1000) / 10 : 0,
      churnPct: payingAtStart > 0 ? Math.round((churned / payingAtStart) * 1000) / 10 : 0,
      churnedThisMonth: churned,
      outletsLive,
      outletsPerTenant: live.length ? Math.round((outletsLive / live.length) * 10) / 10 : 0,
      mrrByMonth: series.map((s) => ({ month: s.month, mrr: money(s.mrr) })),
      featureUse,
      passThrough,
    };
  }
}
