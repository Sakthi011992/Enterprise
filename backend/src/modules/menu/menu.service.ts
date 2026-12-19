import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { isWithinSchedule } from '../../common/pricing/pricing.engine';
import { effectivePrice } from '../multi-outlet/multi-outlet-math';
import { MenuRepository } from './menu.repository';
import { nextClockTime } from './menu-time';

/** Settings used when the outlet has no outlet_settings row yet. */
export const DEFAULT_POS_SETTINGS = {
  serviceChargePercent: 0,
  serviceChargeTypes: ['DINE_IN'],
  roundingMode: 'NEAREST_1',
} as const;

const nullableDecimal = (v: Prisma.Decimal | string | number | null | undefined): Prisma.Decimal | null =>
  v === null || v === undefined ? null : new Prisma.Decimal(v);

@Injectable()
export class MenuService {
  constructor(private repo: MenuRepository) {}

  /**
   * Everything the POS needs in one call, as the current outlet sees it. Inactive rows and products or combos the
   * outlet does not list are left out; `price` is the outlet's effective price (`basePrice` the central one); 86'd
   * products stay with `is86: true` (the outlet's own flag).
   */
  async pos(auth: AuthUser, now: Date = new Date()) {
    const outlet = await this.repo.findOutlet(auth.outletId);
    const timeZone = outlet?.timezone ?? 'Asia/Kolkata';
    const [categories, products, groups, combos, rules, taxClasses, settings, productRows, variantPrices, comboRows] = await Promise.all([
      this.repo.categories(),
      this.repo.products(),
      this.repo.modifierGroups(),
      this.repo.combos(),
      this.repo.priceRules(auth.outletId),
      this.repo.taxClasses(),
      this.repo.outletSettings(auth.outletId),
      this.repo.productOutletRows(auth.outletId),
      this.repo.variantOutletPrices(auth.outletId),
      this.repo.comboOutletRows(auth.outletId),
    ]);
    const outletProduct = new Map(productRows.map((r) => [r.productId, r]));
    const variantOverride = new Map(variantPrices.map((r) => [r.variantId, r.price]));
    const outletCombo = new Map(comboRows.map((r) => [r.comboId, r]));

    // The repository already filters on isActive; the checks here keep the rule explicit and testable.
    const activeCategories = categories.filter((c) => c.isActive);
    const activeProducts = products.filter((p) => p.isActive && !p.deletedAt && outletProduct.get(p.id)?.listed !== false);
    const unlistedProductIds = new Set(productRows.filter((r) => !r.listed).map((r) => r.productId));
    const activeGroups = groups.filter((g) => g.isActive);
    const activeGroupIds = new Set(activeGroups.map((g) => g.id));
    const activeCombos = combos.filter(
      (c) =>
        c.isActive &&
        outletCombo.get(c.id)?.listed !== false &&
        !c.items.some((i) => unlistedProductIds.has(i.productId)),
    );
    const activeRules = rules.filter((r) => r.isActive);
    const activeTaxClasses = taxClasses.filter((t) => t.isActive);

    return {
      categories: activeCategories.map((c) => ({ id: c.id, name: c.name, color: c.color, sortOrder: c.sortOrder })),
      products: activeProducts.map((p) => ({
        id: p.id,
        name: p.name,
        categoryId: p.categoryId,
        price: effectivePrice(p.price, nullableDecimal(outletProduct.get(p.id)?.price)),
        basePrice: p.price,
        is86: outletProduct.get(p.id)?.is86 ?? false,
        imageUrl: p.imageUrl,
        taxClassId: p.taxClassId,
        // VEG | NON_VEG | EGG, or null: drives the veg mark on the POS tile.
        foodType: p.foodType ?? null,
        variants: p.variants
          .filter((v) => v.isActive)
          .map((v) => ({
            id: v.id,
            name: v.name,
            price: effectivePrice(v.price, nullableDecimal(variantOverride.get(v.id))),
            basePrice: v.price,
            isDefault: v.isDefault,
          })),
        modifierGroupIds: p.modifierGroups.map((g) => g.groupId).filter((id) => activeGroupIds.has(id)),
      })),
      modifierGroups: activeGroups.map((g) => ({
        id: g.id,
        name: g.name,
        minSelect: g.minSelect,
        maxSelect: g.maxSelect,
        options: g.options
          .filter((o) => o.isActive)
          .map((o) => ({ id: o.id, name: o.name, priceDelta: o.priceDelta })),
      })),
      combos: activeCombos.map((c) => ({
        id: c.id,
        name: c.name,
        price: effectivePrice(c.price, nullableDecimal(outletCombo.get(c.id)?.price)),
        basePrice: c.price,
        items: c.items.map((i) => ({
          productId: i.productId,
          variantId: i.variantId,
          quantity: i.quantity,
          swapAllowed: i.swapAllowed,
        })),
        availableNow: isWithinSchedule(now, timeZone, c.days, c.startTime, c.endTime),
      })),
      priceRules: activeRules.map((r) => {
        const activeNow = isWithinSchedule(now, timeZone, r.days, r.startTime, r.endTime);
        return {
          id: r.id,
          name: r.name,
          percentOff: r.percentOff,
          categoryIds: r.categoryIds,
          productIds: r.productIds,
          activeNow,
          endsAt: activeNow ? nextClockTime(now, timeZone, r.endTime).toISOString() : null,
        };
      }),
      taxClasses: activeTaxClasses.map((t) => ({
        id: t.id,
        code: t.code,
        name: t.name,
        rate: t.rate,
        isLiquor: t.isLiquor,
        inclusive: t.inclusive,
      })),
      settings: settings
        ? {
            serviceChargePercent: settings.serviceChargePercent,
            serviceChargeTypes: settings.serviceChargeTypes,
            roundingMode: settings.roundingMode,
            // For the Pay screen's UPI QR; staff with POS access see it anyway on the printed QR.
            upiId: settings.upiId ?? null,
            upiPayeeName: settings.upiPayeeName ?? null,
          }
        : { ...DEFAULT_POS_SETTINGS, serviceChargeTypes: [...DEFAULT_POS_SETTINGS.serviceChargeTypes], upiId: null, upiPayeeName: null },
    };
  }
}
