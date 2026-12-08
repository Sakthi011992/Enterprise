import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { addDays, dayWindow } from '../orders/business-day-window';
import { ForecastDay, forecast } from '../saas/saas-math';
import { AiCreditsService } from './ai-credits.service';
import { AiRepository } from './ai.repository';

const KIND = 'DAILY_SUMMARY';
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const inr = (n: number) => `₹${Math.round(n).toLocaleString('en-IN')}`;

export interface DailyFacts {
  date: string;
  outletName: string;
  net: number;
  orders: number;
  covers: number;
  avgTicket: number;
  topItems: { name: string; qty: number }[];
  voids: { count: number; value: number };
  discounts: { total: number; outlierOrders: number };
  stockOuts: string[];
  vsLastWeekPct: number | null;
}

/** 4 to 6 plain sentences from the facts (the fallback, and the Mock provider's answer). */
export function templateSummary(f: DailyFacts): string {
  const s: string[] = [];
  if (f.orders === 0) return `No paid orders were recorded at ${f.outletName} on ${f.date}. Check that the outlet was open and that the day was closed. Stock-outs: ${f.stockOuts.length > 0 ? f.stockOuts.join(', ') : 'none'}.`;
  s.push(`${f.outletName} sold ${inr(f.net)} on ${f.date} across ${f.orders} orders and ${f.covers} covers, an average of ${inr(f.avgTicket)} per order.`);
  if (f.vsLastWeekPct !== null) s.push(`That is ${Math.abs(f.vsLastWeekPct)}% ${f.vsLastWeekPct >= 0 ? 'above' : 'below'} the same day last week.`);
  if (f.topItems.length > 0) s.push(`Top movers were ${f.topItems.map((t) => `${t.name} (${t.qty})`).join(', ')}.`);
  s.push(f.voids.count > 0 ? `${f.voids.count} voided orders worth ${inr(f.voids.value)}${f.discounts.outlierOrders > 0 ? `, and ${f.discounts.outlierOrders} orders had discounts above 25%` : ''}.` : `No voids${f.discounts.outlierOrders > 0 ? `, but ${f.discounts.outlierOrders} orders had discounts above 25%` : ' and no unusual discounts'}.`);
  s.push(f.stockOuts.length > 0 ? `Currently out of stock: ${f.stockOuts.join(', ')}.` : 'Nothing is marked out of stock.');
  return s.join(' ');
}

@Injectable()
export class AiInsightsService {
  constructor(
    private repo: AiRepository,
    private credits: AiCreditsService,
  ) {}

  private async outletOf(outletId: string | undefined, auth: AuthUser) {
    const o = await this.repo.outlet(outletId ?? auth.outletId);
    if (!o) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    return o;
  }

  private async netByDay(outletId: string, tz: string, from: string, to: string) {
    const start = dayWindow(from, tz).start;
    const end = dayWindow(to, tz).start;
    const [orders, items] = await Promise.all([this.repo.paidOrders(outletId, start, end), this.repo.soldItems(outletId, start, end)]);
    return { orders, items };
  }

  async daily(q: { outletId?: string; date?: string }, auth: AuthUser, now: Date = new Date()) {
    const outlet = await this.outletOf(q.outletId, auth);
    if (q.date && !DATE_RE.test(q.date)) throw apiError(400, 'DATE_INVALID', 'date must be YYYY-MM-DD');
    const date = q.date ?? addDays(businessDateFor(now, outlet.timezone), -1);
    const stored = await this.repo.findInsight(outlet.id, toDateOnly(date), KIND);
    if (stored) return { date, text: stored.text, facts: stored.facts, byAi: stored.byAi };

    const facts = await this.factsFor(outlet, date);
    const template = templateSummary(facts);
    let text = template;
    let byAi = false;
    if (this.credits.provider.kind === 'anthropic' && facts.orders > 0) {
      try {
        const left = await this.credits.remaining(auth.tenantId);
        if (left === null || left >= 1) {
          const res = await this.credits.complete(auth.tenantId, {
            system: 'Write 4 to 6 plain sentences summarising yesterday for a restaurant owner from these facts. No bullet points, no markdown, only numbers present in the facts.',
            messages: [{ role: 'user', content: JSON.stringify({ facts, template }) }],
            maxTokens: 400,
            purpose: 'summary',
          });
          if (res.content) {
            text = res.content;
            byAi = true;
          }
        }
      } catch {
        // Out of credits or provider trouble: the template stands.
      }
    }
    await this.repo.upsertInsight({ tenantId: auth.tenantId, outletId: outlet.id, date: toDateOnly(date), kind: KIND, text, facts, byAi });
    return { date, text, facts, byAi };
  }

  private async factsFor(outlet: { id: string; name: string; timezone: string }, date: string): Promise<DailyFacts> {
    const { start, end } = dayWindow(date, outlet.timezone);
    const lastWeek = dayWindow(addDays(date, -7), outlet.timezone);
    const [orders, items, voided, stockOuts, prev] = await Promise.all([
      this.repo.paidOrders(outlet.id, start, end),
      this.repo.soldItems(outlet.id, start, end),
      this.repo.voidedOrders(outlet.id, start, end),
      this.repo.stockOutNames(outlet.id),
      this.repo.paidOrders(outlet.id, lastWeek.start, lastWeek.end),
    ]);
    const netOf = (o: { subtotal: unknown; discountTotal: unknown }) => Number(o.subtotal) - Number(o.discountTotal);
    const net = orders.reduce((s, o) => s + netOf(o), 0);
    const prevNet = prev.reduce((s, o) => s + netOf(o), 0);
    const qty = new Map<string, { name: string; qty: number }>();
    for (const i of items) {
      const k = i.productId as string;
      const cur = qty.get(k) ?? { name: i.productName, qty: 0 };
      cur.qty += i.quantity;
      qty.set(k, cur);
    }
    return {
      date,
      outletName: outlet.name,
      net: Math.round(net * 100) / 100,
      orders: orders.length,
      covers: orders.reduce((s, o) => s + o.covers, 0),
      avgTicket: orders.length > 0 ? Math.round((net / orders.length) * 100) / 100 : 0,
      topItems: [...qty.values()].sort((a, b) => b.qty - a.qty || a.name.localeCompare(b.name)).slice(0, 3),
      voids: { count: voided.length, value: Math.round(voided.reduce((s, o) => s + Number(o.grandTotal), 0) * 100) / 100 },
      discounts: {
        total: Math.round(orders.reduce((s, o) => s + Number(o.discountTotal), 0) * 100) / 100,
        outlierOrders: orders.filter((o) => Number(o.subtotal) > 0 && Number(o.discountTotal) / Number(o.subtotal) > 0.25).length,
      },
      stockOuts,
      vsLastWeekPct: prevNet > 0 ? Math.round(((net - prevNet) / prevNet) * 100) : null,
    };
  }

  /** Statistical, no credits: `forecast()` over the last 8 weeks of daily outlet sales. */
  async forecast(q: { outletId?: string; days?: number }, auth: AuthUser, now: Date = new Date()) {
    const outlet = await this.outletOf(q.outletId, auth);
    const days = Math.min(14, Math.max(1, Math.floor(q.days ?? 7) || 7));
    const today = businessDateFor(now, outlet.timezone);
    const { orders, items } = await this.netByDay(outlet.id, outlet.timezone, addDays(today, -56), today);
    const byDay = new Map<string, ForecastDay>();
    const day = (d: string) => byDay.get(d) ?? (byDay.set(d, { date: d, net: 0, covers: 0, items: {} }), byDay.get(d)!);
    for (const o of orders) {
      const h = day(businessDateFor(o.createdAt, outlet.timezone));
      h.net += Number(o.subtotal) - Number(o.discountTotal);
      h.covers += o.covers;
    }
    for (const i of items) {
      const h = day(businessDateFor(i.order.createdAt, outlet.timezone));
      h.items[i.productId as string] = (h.items[i.productId as string] ?? 0) + i.quantity;
    }
    const result = forecast([...byDay.values()], today, days);
    const names = new Map((await this.repo.productNames(result.topItems.map((t) => t.productId))).map((p) => [p.id, p.name]));
    return { days: result.days, topItems: result.topItems.map((t) => ({ productId: t.productId, name: names.get(t.productId) ?? 'Item', qty: t.qty })) };
  }
}
