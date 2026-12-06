import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

type Tx = Prisma.TransactionClient;

/** Data access for the outlet price matrix and outlet overrides. Only this class touches Prisma. */
@Injectable()
export class MenuOutletsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  /** Active outlets among `ids`, by code. */
  outlets(ids: string[]) {
    return this.prisma.outlet.findMany({
      where: { id: { in: ids }, isActive: true },
      select: { id: true, name: true, code: true },
      orderBy: { code: 'asc' },
    });
  }

  currentOutletOwnership(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { ownership: true } });
  }

  products(filter: { categoryIds?: string[]; productIds?: string[]; search?: string }) {
    const or: Prisma.ProductWhereInput[] = [];
    if (filter.categoryIds?.length) or.push({ categoryId: { in: filter.categoryIds } });
    if (filter.productIds?.length) or.push({ id: { in: filter.productIds } });
    return this.prisma.product.findMany({
      where: {
        deletedAt: null,
        isActive: true,
        ...(or.length > 0 ? { OR: or } : {}),
        ...(filter.search ? { name: { contains: filter.search, mode: 'insensitive' } } : {}),
      },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      select: {
        id: true,
        name: true,
        price: true,
        categoryId: true,
        category: { select: { name: true } },
        variants: {
          where: { isActive: true },
          orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
          select: { id: true, name: true, price: true },
        },
      },
    });
  }

  combos(search?: string) {
    return this.prisma.combo.findMany({
      where: { isActive: true, ...(search ? { name: { contains: search, mode: 'insensitive' } } : {}) },
      orderBy: { name: 'asc' },
      select: { id: true, name: true, price: true },
    });
  }

  productRows(outletIds: string[]) {
    return this.prisma.productOutlet.findMany({
      where: { outletId: { in: outletIds } },
      select: { productId: true, outletId: true, price: true, listed: true, is86: true },
    });
  }

  variantRows(outletIds: string[]) {
    return this.prisma.variantOutletPrice.findMany({
      where: { outletId: { in: outletIds } },
      select: { variantId: true, outletId: true, price: true },
    });
  }

  comboRows(outletIds: string[]) {
    return this.prisma.comboOutlet.findMany({
      where: { outletId: { in: outletIds } },
      select: { comboId: true, outletId: true, price: true, listed: true },
    });
  }

  // ---- id checks (tenant filter comes from the extension) -------------------

  countProducts(ids: string[]) {
    return this.prisma.product.count({ where: { id: { in: ids }, deletedAt: null } });
  }

  /** ProductVariant has no tenantId, so the tenant check goes through its product. */
  countVariants(tenantId: string, ids: string[]) {
    return this.prisma.productVariant.count({ where: { id: { in: ids }, product: { tenantId, deletedAt: null } } });
  }

  countCombos(ids: string[]) {
    return this.prisma.combo.count({ where: { id: { in: ids } } });
  }

  // ---- writes ----------------------------------------------------------------

  /** Price and/or listing of a product at an outlet; the 86 flags of an existing row are left alone. */
  upsertProduct(
    tx: Tx,
    tenantId: string,
    productId: string,
    outletId: string,
    patch: { price?: Prisma.Decimal | null; listed?: boolean },
  ) {
    return tx.productOutlet.upsert({
      where: { productId_outletId: { productId, outletId } },
      create: { productId, outletId, tenantId, price: patch.price ?? null, listed: patch.listed ?? true },
      update: {
        ...(patch.price !== undefined ? { price: patch.price } : {}),
        ...(patch.listed !== undefined ? { listed: patch.listed } : {}),
      },
    });
  }

  upsertVariant(tx: Tx, tenantId: string, variantId: string, outletId: string, price: Prisma.Decimal) {
    return tx.variantOutletPrice.upsert({
      where: { variantId_outletId: { variantId, outletId } },
      create: { variantId, outletId, tenantId, price },
      update: { price },
    });
  }

  clearVariant(tx: Tx, variantId: string, outletId: string) {
    return tx.variantOutletPrice.deleteMany({ where: { variantId, outletId } });
  }

  upsertCombo(
    tx: Tx,
    tenantId: string,
    comboId: string,
    outletId: string,
    patch: { price?: Prisma.Decimal | null; listed?: boolean },
  ) {
    return tx.comboOutlet.upsert({
      where: { comboId_outletId: { comboId, outletId } },
      create: { comboId, outletId, tenantId, price: patch.price ?? null, listed: patch.listed ?? true },
      update: {
        ...(patch.price !== undefined ? { price: patch.price } : {}),
        ...(patch.listed !== undefined ? { listed: patch.listed } : {}),
      },
    });
  }
}
