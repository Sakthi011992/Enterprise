import { Injectable } from '@nestjs/common';
import { IndentStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

export type Tx = Prisma.TransactionClient;

export type IndentRow = Prisma.IndentGetPayload<{ include: { lines: true } }>;
export type RecipeRow = Prisma.ProductionRecipeGetPayload<{ include: { lines: true } }>;
export type OutletRow = Prisma.OutletGetPayload<{ include: { franchise: true } }>;
export type ItemRow = Prisma.StockItemGetPayload<Record<string, never>>;
export type BatchRow = Prisma.ProductionBatchGetPayload<Record<string, never>>;

/** Data access of the supply chain: indents, production recipes and batches. Stock moves go through StockLedgerService. */
@Injectable()
export class SupplyRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  // ---------------------------------------------------------------------------
  // Outlets, locations, items, levels, users
  // ---------------------------------------------------------------------------

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  findOutlet(id: string, tx?: Tx): Promise<OutletRow | null> {
    return (tx ?? this.prisma).outlet.findFirst({ where: { id }, include: { franchise: true } });
  }

  /** Outlets that can supply `requesterId`: active, not a franchise, not the requester itself. */
  supplierOutlets(requesterId: string) {
    return this.prisma.outlet.findMany({
      where: { isActive: true, ownership: 'COMPANY_OWNED', id: { not: requesterId } },
      select: { id: true, name: true, code: true, kind: true, ownership: true, isActive: true },
      orderBy: { name: 'asc' },
    });
  }

  findOutletsByIds(ids: string[]) {
    return this.prisma.outlet.findMany({
      where: { id: { in: ids } },
      select: { id: true, name: true, code: true, kind: true, ownership: true, isActive: true },
    });
  }

  findLocation(id: string, tx?: Tx) {
    return (tx ?? this.prisma).stockLocation.findFirst({
      where: { id },
      select: { id: true, outletId: true, name: true, isActive: true },
    });
  }

  findLocationsByIds(ids: string[]) {
    return this.prisma.stockLocation.findMany({
      where: { id: { in: ids } },
      select: { id: true, outletId: true, name: true, isActive: true },
    });
  }

  /** Every active location id of an outlet. */
  async activeLocationIds(outletId: string): Promise<string[]> {
    const rows = await this.prisma.stockLocation.findMany({ where: { outletId, isActive: true }, select: { id: true } });
    return rows.map((r) => r.id);
  }

  findItems(ids: string[], tx?: Tx): Promise<ItemRow[]> {
    return (tx ?? this.prisma).stockItem.findMany({ where: { id: { in: ids } } });
  }

  levelsAt(locationIds: string[], stockItemIds: string[]) {
    return this.prisma.stockLevel.findMany({
      where: { locationId: { in: locationIds }, stockItemId: { in: stockItemIds } },
      select: { locationId: true, stockItemId: true, onHand: true, parLevel: true },
    });
  }

  /** Levels with a par at one location (suggest from par). */
  parLevelsAt(locationId: string) {
    return this.prisma.stockLevel.findMany({
      where: { locationId, parLevel: { gt: 0 } },
      select: { stockItemId: true, onHand: true, parLevel: true },
    });
  }

  /** Items the outlet stocks: those with a level row at one of its active locations. */
  async stockedItemIds(outletId: string, stockItemIds: string[]): Promise<Set<string>> {
    if (stockItemIds.length === 0) return new Set();
    const rows = await this.prisma.stockLevel.findMany({
      where: { stockItemId: { in: stockItemIds }, location: { outletId, isActive: true } },
      select: { stockItemId: true },
    });
    return new Set(rows.map((r) => r.stockItemId));
  }

  findUsers(ids: string[]) {
    return this.prisma.user.findMany({
      where: { id: { in: ids } },
      select: { id: true, username: true, displayName: true },
    });
  }

  createNotification(tx: Tx, data: Prisma.NotificationUncheckedCreateInput) {
    return tx.notification.create({ data });
  }

  // ---------------------------------------------------------------------------
  // Indents
  // ---------------------------------------------------------------------------

  findIndent(id: string, tx?: Tx): Promise<IndentRow | null> {
    return (tx ?? this.prisma).indent.findFirst({
      where: { id },
      include: { lines: { orderBy: { id: 'asc' } } },
    });
  }

  listIndents(where: Prisma.IndentWhereInput): Promise<IndentRow[]> {
    return this.prisma.indent.findMany({
      where,
      include: { lines: true },
      orderBy: [{ neededBy: 'asc' }, { createdAt: 'desc' }],
      take: 500,
    });
  }

  createIndent(tx: Tx, data: Prisma.IndentUncheckedCreateInput): Promise<IndentRow> {
    return tx.indent.create({ data, include: { lines: true } });
  }

  updateIndent(tx: Tx, id: string, data: Prisma.IndentUncheckedUpdateInput) {
    return tx.indent.update({ where: { id }, data });
  }

  /**
   * Status transition guarded in the database: only moves the indent when it is still in one of `from`. Returns false
   * when somebody else got there first (two dispatches at once), so the caller can refuse.
   */
  async moveStatus(
    tx: Tx,
    id: string,
    from: IndentStatus[],
    data: Prisma.IndentUncheckedUpdateManyInput,
  ): Promise<boolean> {
    const res = await tx.indent.updateMany({ where: { id, status: { in: from } }, data });
    return res.count === 1;
  }

  replaceLines(tx: Tx, indentId: string, lines: { stockItemId: string; qtyRequested: Prisma.Decimal; note: string | null }[]) {
    return tx.indentLine
      .deleteMany({ where: { indentId } })
      .then(() => tx.indentLine.createMany({ data: lines.map((l) => ({ indentId, ...l })) }));
  }

  updateLine(tx: Tx, id: string, data: Prisma.IndentLineUncheckedUpdateInput) {
    return tx.indentLine.update({ where: { id }, data });
  }

  /** Indents waiting on the supplier, for the dispatch board. */
  boardIndents(fromOutletId: string, neededByUpTo: Date | null): Promise<IndentRow[]> {
    return this.prisma.indent.findMany({
      where: {
        fromOutletId,
        status: { in: ['SUBMITTED', 'ACCEPTED'] },
        ...(neededByUpTo ? { neededBy: { lte: neededByUpTo } } : {}),
      },
      include: { lines: true },
      orderBy: [{ neededBy: 'asc' }, { createdAt: 'asc' }],
      take: 500,
    });
  }

  // ---------------------------------------------------------------------------
  // Production
  // ---------------------------------------------------------------------------

  listRecipes(): Promise<RecipeRow[]> {
    return this.prisma.productionRecipe.findMany({
      include: { lines: { orderBy: { id: 'asc' } } },
      orderBy: { createdAt: 'asc' },
    });
  }

  findRecipe(id: string, tx?: Tx): Promise<RecipeRow | null> {
    return (tx ?? this.prisma).productionRecipe.findFirst({ where: { id }, include: { lines: { orderBy: { id: 'asc' } } } });
  }

  findRecipeByOutput(outputStockItemId: string): Promise<RecipeRow | null> {
    return this.prisma.productionRecipe.findFirst({ where: { outputStockItemId }, include: { lines: true } });
  }

  createRecipe(tx: Tx, data: Prisma.ProductionRecipeUncheckedCreateInput) {
    return tx.productionRecipe.create({ data });
  }

  updateRecipe(tx: Tx, id: string, data: Prisma.ProductionRecipeUncheckedUpdateInput) {
    return tx.productionRecipe.update({ where: { id }, data });
  }

  replaceRecipeLines(tx: Tx, recipeId: string, lines: { stockItemId: string; qty: Prisma.Decimal }[]) {
    return tx.productionRecipeLine
      .deleteMany({ where: { recipeId } })
      .then(() => tx.productionRecipeLine.createMany({ data: lines.map((l) => ({ recipeId, ...l })) }));
  }

  listBatches(outletId: string, range: { gte: Date; lte: Date }): Promise<BatchRow[]> {
    return this.prisma.productionBatch.findMany({
      where: { outletId, createdAt: range },
      orderBy: { createdAt: 'desc' },
      take: 300,
    });
  }

  findBatch(outletId: string, id: string): Promise<BatchRow | null> {
    return this.prisma.productionBatch.findFirst({ where: { id, outletId } });
  }

  createBatch(tx: Tx, data: Prisma.ProductionBatchUncheckedCreateInput) {
    return tx.productionBatch.create({ data });
  }
}
