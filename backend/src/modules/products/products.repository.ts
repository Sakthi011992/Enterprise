import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

@Injectable()
export class ProductsRepository {
  constructor(private prisma: PrismaService) {}

  findAll(where: Prisma.ProductWhereInput, skip: number, take: number) {
    return this.prisma.$transaction([
      // Active variants ride along so the menu list can show a price range without a call per row.
      this.prisma.product.findMany({
        where,
        skip,
        take,
        orderBy: { name: 'asc' },
        include: {
          variants: {
            where: { isActive: true },
            select: { id: true, name: true, price: true, isDefault: true, sortOrder: true },
            orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
          },
        },
      }),
      this.prisma.product.count({ where }),
    ]);
  }

  findOne(id: string) {
    return this.prisma.product.findFirst({
      where: { id, deletedAt: null },
      include: {
        variants: { orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }] },
        modifierGroups: { select: { groupId: true, sortOrder: true }, orderBy: { sortOrder: 'asc' } },
      },
    });
  }

  findManyByIds(ids: string[]) {
    return this.prisma.product.findMany({
      where: { id: { in: ids }, deletedAt: null, isActive: true },
    });
  }

  /**
   * tenantId is filled in by the tenant-scope extension. `notListedAt` outlets get ProductOutlet(listed = false) rows
   * in the same transaction (the outlet model is not in the loosely typed delegates, so tenantId is passed here).
   */
  create(
    data: Omit<Prisma.ProductUncheckedCreateInput, 'tenantId'>,
    notListedAt: { tenantId: string; outletIds: string[] } = { tenantId: '', outletIds: [] },
  ) {
    return this.prisma.$transaction(async (tx) => {
      // The transaction client isn't loosely typed, so tenantId is set here (the scope extension sets it too).
      const product = await tx.product.create({
        data: { ...data, tenantId: notListedAt.tenantId } as Prisma.ProductUncheckedCreateInput,
      });
      if (notListedAt.outletIds.length > 0) {
        await tx.productOutlet.createMany({
          data: notListedAt.outletIds.map((outletId) => ({
            productId: product.id,
            outletId,
            tenantId: notListedAt.tenantId,
            listed: false,
          })),
        });
      }
      return product;
    });
  }

  /** Outlets of the tenant among `ids` (tenant filter from the extension). */
  countOutlets(ids: string[]) {
    return this.prisma.outlet.count({ where: { id: { in: ids } } });
  }

  // ---- per-outlet menu rows ------------------------------------------------

  findOutletRows(outletId: string, productIds: string[]) {
    return this.prisma.productOutlet.findMany({
      where: { outletId, productId: { in: productIds } },
      select: { productId: true, is86: true },
    });
  }

  findOutletRow(productId: string, outletId: string) {
    return this.prisma.productOutlet.findFirst({ where: { productId, outletId }, select: { is86: true, listed: true } });
  }

  /** Manual 86 at one outlet: the row is created when missing; a manual change always clears auto86. */
  setOutlet86(productId: string, outletId: string, tenantId: string, is86: boolean) {
    return this.prisma.productOutlet.upsert({
      where: { productId_outletId: { productId, outletId } },
      create: { productId, outletId, tenantId, is86, auto86: false },
      update: { is86, auto86: false },
    });
  }

  update(id: string, data: Prisma.ProductUncheckedUpdateInput) {
    return this.prisma.product.update({ where: { id }, data });
  }

  softDelete(id: string) {
    return this.prisma.product.update({
      where: { id },
      data: { deletedAt: new Date(), isActive: false },
    });
  }

  // ---- category and tax class checks (tenant scoped by the Prisma extension) ----

  findActiveCategory(id: string) {
    return this.prisma.category.findFirst({ where: { id, isActive: true }, select: { id: true } });
  }

  findActiveTaxClass(id: string) {
    return this.prisma.taxClass.findFirst({ where: { id, isActive: true }, select: { id: true } });
  }

  countActiveModifierGroups(ids: string[]) {
    return this.prisma.modifierGroup.count({ where: { id: { in: ids }, isActive: true } });
  }

  // ---- variants ----------------------------------------------------------

  findVariants(productId: string) {
    return this.prisma.productVariant.findMany({
      where: { productId },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
    });
  }

  /**
   * Applies a variant list: rows with an id are updated, rows without one are created, and existing
   * variants not in the list are deactivated (order lines keep their snapshot name and price).
   */
  replaceVariants(
    productId: string,
    rows: { id?: string; name: string; price: Prisma.Decimal; isDefault: boolean; sortOrder: number }[],
  ) {
    return this.prisma.$transaction(async (tx) => {
      const keep = rows.map((r) => r.id).filter((id): id is string => !!id);
      await tx.productVariant.updateMany({
        where: { productId, id: { notIn: keep }, isActive: true },
        data: { isActive: false, isDefault: false },
      });
      for (const row of rows) {
        const data = { name: row.name, price: row.price, isDefault: row.isDefault, sortOrder: row.sortOrder, isActive: true };
        if (row.id) {
          await tx.productVariant.update({ where: { id: row.id }, data });
        } else {
          await tx.productVariant.create({ data: { productId, ...data } });
        }
      }
      return tx.productVariant.findMany({
        where: { productId },
        orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      });
    });
  }

  // ---- modifier groups ---------------------------------------------------

  replaceModifierGroups(productId: string, groupIds: string[]) {
    return this.prisma.$transaction(async (tx) => {
      await tx.productModifierGroup.deleteMany({ where: { productId } });
      if (groupIds.length > 0) {
        await tx.productModifierGroup.createMany({
          data: groupIds.map((groupId, sortOrder) => ({ productId, groupId, sortOrder })),
        });
      }
      return tx.productModifierGroup.findMany({ where: { productId }, orderBy: { sortOrder: 'asc' } });
    });
  }

  // ---- notifications (outlet-level alerts) --------------------------------

  createOutletNotification(data: { tenantId: string; outletId: string; title: string; body: string; productId: string }) {
    return this.prisma.notification.create({
      data: {
        tenantId: data.tenantId,
        outletId: data.outletId,
        type: 'stock',
        title: data.title,
        body: data.body,
        data: { productId: data.productId },
      },
    });
  }
}
