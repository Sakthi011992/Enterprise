import { Injectable } from '@nestjs/common';
import { OutletOwnership, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { intersectOutletIds, OutletScopeService } from '../../common/tenancy/outlet-scope';
import { levelAtLeast } from '../../common/permissions/catalog';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { adjustPrice, effectivePrice, PriceRounding } from '../multi-outlet/multi-outlet-math';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent } from '../realtime/realtime.types';
import { BulkOutletPricesDto, OutletPriceChangeDto, OutletPricesQueryDto, PutOutletPricesDto } from './dto/menu-outlets.dto';
import { MenuOutletsRepository } from './menu-outlets.repository';

const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal | string | number) => D(v).toFixed(2);

export interface PriceCell {
  outletId: string;
  price: string | null;
  listed: boolean;
  is86: boolean;
}
export interface MatrixVariantRow {
  variantId: string;
  name: string;
  basePrice: string;
  cells: { outletId: string; price: string | null }[];
}
export interface MatrixProductRow {
  productId: string;
  name: string;
  categoryId: string | null;
  categoryName: string | null;
  basePrice: string;
  cells: PriceCell[];
  variants: MatrixVariantRow[];
}
export interface MatrixComboRow {
  comboId: string;
  name: string;
  basePrice: string;
  cells: { outletId: string; price: string | null; listed: boolean }[];
}
export interface OutletPriceMatrix {
  outlets: { id: string; name: string; code: string }[];
  rows: MatrixProductRow[];
  combos: MatrixComboRow[];
}
export interface BulkChange {
  productId: string;
  variantId: string | null;
  name: string;
  from: string;
  to: string | null;
}

/** Merged change for one (outlet, product | variant | combo) target; the last value of each field wins. */
interface MergedChange {
  outletId: string;
  kind: 'product' | 'variant' | 'combo';
  id: string;
  price?: Prisma.Decimal | null;
  listed?: boolean;
}

const AUDIT_DETAIL_CAP = 200;

/**
 * Outlet price matrix (PLAN 2.4): per-outlet price, listing and 86 over the central menu. Callers with `menu.central`
 * work on any outlet of their head-office scope; others (menu.edit) only on their current outlet, as does anyone
 * signed in at a franchise outlet.
 */
@Injectable()
export class MenuOutletsService {
  constructor(
    private repo: MenuOutletsRepository,
    private scope: OutletScopeService,
    private audit: AuditTrailService,
    private realtime: RealtimeService,
  ) {}

  /** The outlets this caller may read or change. */
  async allowedOutletIds(auth: AuthUser): Promise<string[]> {
    const central = levelAtLeast(auth.permissions['menu.central']?.level ?? 'NONE', 'EDIT');
    if (central) {
      const own = await this.repo.currentOutletOwnership(auth.outletId);
      if (own?.ownership !== OutletOwnership.FRANCHISE) return this.scope.hoScope(auth);
    }
    return [auth.outletId];
  }

  async matrix(auth: AuthUser, q: OutletPricesQueryDto): Promise<OutletPriceMatrix> {
    const requested = q.outletIds ? q.outletIds.split(',') : undefined;
    const ids = intersectOutletIds(await this.allowedOutletIds(auth), requested);
    const [outlets, products, combos, productRows, variantRows, comboRows] = await Promise.all([
      this.repo.outlets(ids),
      this.repo.products({ categoryIds: q.categoryId ? [q.categoryId] : undefined, search: q.search }),
      q.categoryId ? Promise.resolve([] as { id: string; name: string; price: Prisma.Decimal }[]) : this.repo.combos(q.search),
      this.repo.productRows(ids),
      this.repo.variantRows(ids),
      this.repo.comboRows(ids),
    ]);
    const outletList = outlets.map((o) => ({ id: o.id, name: o.name, code: o.code }));
    const pRow = new Map(productRows.map((r) => [`${r.productId}|${r.outletId}`, r]));
    const vRow = new Map(variantRows.map((r) => [`${r.variantId}|${r.outletId}`, r]));
    const cRow = new Map(comboRows.map((r) => [`${r.comboId}|${r.outletId}`, r]));

    return {
      outlets: outletList,
      rows: products.map((p) => ({
        productId: p.id,
        name: p.name,
        categoryId: p.categoryId,
        categoryName: p.category?.name ?? null,
        basePrice: money(p.price),
        cells: outletList.map((o) => {
          const r = pRow.get(`${p.id}|${o.id}`);
          return { outletId: o.id, price: r?.price ? money(r.price) : null, listed: r?.listed ?? true, is86: r?.is86 ?? false };
        }),
        variants: p.variants.map((v) => ({
          variantId: v.id,
          name: v.name,
          basePrice: money(v.price),
          cells: outletList.map((o) => {
            const r = vRow.get(`${v.id}|${o.id}`);
            return { outletId: o.id, price: r ? money(r.price) : null };
          }),
        })),
      })),
      combos: combos.map((c) => ({
        comboId: c.id,
        name: c.name,
        basePrice: money(c.price),
        cells: outletList.map((o) => {
          const r = cRow.get(`${c.id}|${o.id}`);
          return { outletId: o.id, price: r?.price ? money(r.price) : null, listed: r?.listed ?? true };
        }),
      })),
    };
  }

  /** PUT /menu/outlet-prices: one transaction, one audit row and one `menu.updated` event per outlet touched. */
  async apply(auth: AuthUser, dto: PutOutletPricesDto): Promise<{ updated: number }> {
    const allowed = new Set(await this.allowedOutletIds(auth));
    const merged = this.merge(dto.changes, allowed);
    await this.assertTargetsExist(auth.tenantId, merged);
    await this.write(auth, merged);
    return { updated: merged.size };
  }

  /** POST /menu/outlet-prices/bulk: "+10 % at Rooftop, round to 5" on base prices, or clear the outlet's overrides. */
  async bulk(auth: AuthUser, dto: BulkOutletPricesDto): Promise<{ changes: BulkChange[] }> {
    const allowed = new Set(await this.allowedOutletIds(auth));
    if (!allowed.has(dto.outletId)) throw apiError(403, 'OUTLET_SCOPE', 'You do not have access to that outlet.');
    let percent: Prisma.Decimal | null = null;
    if (dto.mode === 'PERCENT') {
      if (dto.percent === undefined) throw apiError(400, 'PERCENT_REQUIRED', 'percent is required for mode PERCENT');
      percent = D(dto.percent);
      if (percent.lt(-100)) throw apiError(400, 'PERCENT_INVALID', 'percent cannot lower prices below zero');
    }
    const rounding: PriceRounding = dto.rounding ?? 'NONE';

    const [products, productRows, variantRows] = await Promise.all([
      this.repo.products({ categoryIds: dto.categoryIds, productIds: dto.productIds }),
      this.repo.productRows([dto.outletId]),
      this.repo.variantRows([dto.outletId]),
    ]);
    const pRow = new Map(productRows.map((r) => [r.productId, r]));
    const vRow = new Map(variantRows.map((r) => [r.variantId, r]));

    const changes: BulkChange[] = [];
    const merged = new Map<string, MergedChange>();
    const push = (c: BulkChange, m: MergedChange) => {
      changes.push(c);
      merged.set(`${m.kind}|${m.id}`, m);
    };

    for (const p of products) {
      const override = pRow.get(p.id)?.price ?? null;
      const current = effectivePrice(D(p.price), override ? D(override) : null);
      if (dto.mode === 'CLEAR') {
        if (override) {
          push(
            { productId: p.id, variantId: null, name: p.name, from: money(current), to: null },
            { outletId: dto.outletId, kind: 'product', id: p.id, price: null },
          );
        }
      } else {
        const to = adjustPrice(D(p.price), percent!, rounding);
        if (!to.eq(current)) {
          push(
            { productId: p.id, variantId: null, name: p.name, from: money(current), to: money(to) },
            { outletId: dto.outletId, kind: 'product', id: p.id, price: to },
          );
        }
      }
      for (const v of p.variants) {
        const vOverride = vRow.get(v.id)?.price ?? null;
        const vCurrent = effectivePrice(D(v.price), vOverride ? D(vOverride) : null);
        const name = `${p.name} (${v.name})`;
        if (dto.mode === 'CLEAR') {
          if (vOverride) {
            push(
              { productId: p.id, variantId: v.id, name, from: money(vCurrent), to: null },
              { outletId: dto.outletId, kind: 'variant', id: v.id, price: null },
            );
          }
        } else {
          const to = adjustPrice(D(v.price), percent!, rounding);
          if (!to.eq(vCurrent)) {
            push(
              { productId: p.id, variantId: v.id, name, from: money(vCurrent), to: money(to) },
              { outletId: dto.outletId, kind: 'variant', id: v.id, price: to },
            );
          }
        }
      }
    }

    if (!dto.dryRun && merged.size > 0) await this.write(auth, merged);
    return { changes };
  }

  // ---- internals ---------------------------------------------------------------

  private merge(changes: OutletPriceChangeDto[], allowed: Set<string>): Map<string, MergedChange> {
    const merged = new Map<string, MergedChange>();
    for (const c of changes) {
      if (!allowed.has(c.outletId)) throw apiError(403, 'OUTLET_SCOPE', 'You do not have access to that outlet.', { outletId: c.outletId });
      const targets = [c.productId, c.variantId, c.comboId].filter((x) => x !== undefined && x !== null);
      if (targets.length !== 1) {
        throw apiError(400, 'CHANGE_TARGET_INVALID', 'Each change needs exactly one of productId, variantId or comboId');
      }
      const kind = c.productId ? 'product' : c.variantId ? 'variant' : 'combo';
      const id = (c.productId ?? c.variantId ?? c.comboId)!;
      if (kind === 'variant' && c.listed !== undefined) {
        throw apiError(400, 'CHANGE_INVALID', 'A size has no listing; set listed on the product', { variantId: id });
      }
      if (c.price === undefined && c.listed === undefined) {
        throw apiError(400, 'CHANGE_INVALID', 'A change needs a price or listed', { id });
      }
      const key = `${c.outletId}|${kind}|${id}`;
      const m: MergedChange = merged.get(key) ?? { outletId: c.outletId, kind, id };
      if (c.price !== undefined) m.price = c.price === null ? null : D(c.price);
      if (c.listed !== undefined) m.listed = c.listed;
      merged.set(key, m);
    }
    return merged;
  }

  private async assertTargetsExist(tenantId: string, merged: Map<string, MergedChange>) {
    const ids = (kind: MergedChange['kind']) => [...new Set([...merged.values()].filter((m) => m.kind === kind).map((m) => m.id))];
    const checks: [string[], () => Promise<number>, string][] = [
      [ids('product'), () => this.repo.countProducts(ids('product')), 'PRODUCT_NOT_FOUND'],
      [ids('variant'), () => this.repo.countVariants(tenantId, ids('variant')), 'VARIANT_NOT_FOUND'],
      [ids('combo'), () => this.repo.countCombos(ids('combo')), 'COMBO_NOT_FOUND'],
    ];
    for (const [list, count, code] of checks) {
      if (list.length > 0 && (await count()) !== list.length) throw apiError(400, code, 'A product, size or combo does not exist');
    }
  }

  /** Applies merged changes (keys carry no meaning here: each entry holds its outlet). */
  private async write(auth: AuthUser, merged: Map<string, MergedChange>): Promise<void> {
    const byOutlet = new Map<string, MergedChange[]>();
    for (const m of merged.values()) byOutlet.set(m.outletId, [...(byOutlet.get(m.outletId) ?? []), m]);

    await this.repo.transaction(async (tx) => {
      for (const m of merged.values()) {
        if (m.kind === 'product') {
          await this.repo.upsertProduct(tx, auth.tenantId, m.id, m.outletId, { price: m.price, listed: m.listed });
        } else if (m.kind === 'combo') {
          await this.repo.upsertCombo(tx, auth.tenantId, m.id, m.outletId, { price: m.price, listed: m.listed });
        } else if (m.price === null) {
          await this.repo.clearVariant(tx, m.id, m.outletId);
        } else if (m.price !== undefined) {
          await this.repo.upsertVariant(tx, auth.tenantId, m.id, m.outletId, m.price);
        }
      }
      for (const [outletId, list] of byOutlet) {
        await this.audit.record(tx, {
          tenantId: auth.tenantId,
          actorId: auth.userId,
          action: 'menu.outletPrice',
          entity: 'Outlet',
          entityId: outletId,
          metadata: {
            outletId,
            count: list.length,
            changes: list.slice(0, AUDIT_DETAIL_CAP).map((m) => ({
              kind: m.kind,
              id: m.id,
              ...(m.price !== undefined ? { price: m.price === null ? null : m.price.toFixed(2) } : {}),
              ...(m.listed !== undefined ? { listed: m.listed } : {}),
            })),
          },
        });
      }
    });

    this.realtime.publish(
      [...byOutlet.keys()].map((outletId) => outletEvent(outletId, 'menu.updated', { reason: 'outletPrice' })),
    );
  }
}
