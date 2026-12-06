import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor } from '../../common/pricing/business-date';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { dateInput, decimalInput } from '../inventory/decimal-input';
import { cost6, money2, qty3, userName } from '../inventory/inventory-views';
import { ledgerContext, publishLedgerEvents } from '../inventory/ledger-context';
import { productionCost } from '../multi-outlet/multi-outlet-math';
import { dayWindow } from '../orders/business-day-window';
import { RealtimeService } from '../realtime/realtime.service';
import { DocumentNumberRepository } from '../stock-core/document-number.repository';
import { MovementInput, StockLedgerService } from '../stock-core/stock-ledger.service';
import { nextDocNumber } from '../stock-core/stock-math';
import { ProductionBatchDto, ProductionListQueryDto, RecipeDto } from './dto/supply.dto';
import { scaleRecipe } from './supply-rules';
import { BatchView, batchView, RecipeView, recipeView } from './supply-views';
import { ItemRow, SupplyRepository } from './supply.repository';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

/**
 * Production recipes and batches of the central kitchen (PLAN 2.5, D-10). A batch consumes its inputs
 * (PRODUCTION_OUT) and makes the output (PRODUCTION_IN, costed from the inputs, moving the weighted average like a
 * receipt). Stock only: inventory to inventory at one outlet, so there is no journal. Liquor is refused.
 */
@Injectable()
export class ProductionService {
  constructor(
    private repo: SupplyRepository,
    private docs: DocumentNumberRepository,
    private ledger: StockLedgerService,
    private realtime: RealtimeService,
    private audit: AuditTrailService,
  ) {}

  // ---------------------------------------------------------------------------
  // Recipes
  // ---------------------------------------------------------------------------

  async listRecipes(): Promise<{ data: RecipeView[] }> {
    const rows = await this.repo.listRecipes();
    const items = await this.itemMap(rows.flatMap((r) => [r.outputStockItemId, ...r.lines.map((l) => l.stockItemId)]));
    return { data: rows.map((r) => recipeView(r, items)) };
  }

  async createRecipe(dto: RecipeDto, auth: AuthUser): Promise<RecipeView> {
    const parsed = await this.parseRecipe(dto);
    const existing = await this.repo.findRecipeByOutput(dto.outputStockItemId);
    if (existing && existing.active) {
      throw apiError(409, 'RECIPE_EXISTS', 'This item already has a production recipe', { recipeId: existing.id });
    }
    const id = await this.repo.transaction(async (tx) => {
      // A recipe that was switched off comes back to life instead of clashing with the unique output.
      const recipe = existing
        ? await this.repo.updateRecipe(tx, existing.id, { outputQty: parsed.outputQty, note: dto.note ?? null, active: true })
        : await this.repo.createRecipe(tx, {
            tenantId: auth.tenantId,
            outputStockItemId: dto.outputStockItemId,
            outputQty: parsed.outputQty,
            note: dto.note ?? null,
          });
      await this.repo.replaceRecipeLines(tx, recipe.id, parsed.lines);
      await this.record(tx, auth, 'supply.recipe.create', recipe.id, { output: dto.outputStockItemId });
      return recipe.id;
    });
    return this.recipeById(id);
  }

  async updateRecipe(id: string, dto: RecipeDto, auth: AuthUser): Promise<RecipeView> {
    const current = await this.repo.findRecipe(id);
    if (!current) throw apiError(404, 'RECIPE_NOT_FOUND', 'Recipe not found');
    const parsed = await this.parseRecipe(dto);
    if (dto.outputStockItemId !== current.outputStockItemId) {
      const clash = await this.repo.findRecipeByOutput(dto.outputStockItemId);
      if (clash && clash.id !== id) {
        throw apiError(409, 'RECIPE_EXISTS', 'This item already has a production recipe', { recipeId: clash.id });
      }
    }
    await this.repo.transaction(async (tx) => {
      await this.repo.updateRecipe(tx, id, {
        outputStockItemId: dto.outputStockItemId,
        outputQty: parsed.outputQty,
        note: dto.note ?? null,
        ...(dto.active !== undefined ? { active: dto.active } : {}),
      });
      await this.repo.replaceRecipeLines(tx, id, parsed.lines);
      await this.record(tx, auth, 'supply.recipe.update', id, { output: dto.outputStockItemId });
    });
    return this.recipeById(id);
  }

  /** DELETE = active false (batches already made keep pointing at the recipe). */
  async deactivateRecipe(id: string, auth: AuthUser): Promise<{ id: string; active: false }> {
    const current = await this.repo.findRecipe(id);
    if (!current) throw apiError(404, 'RECIPE_NOT_FOUND', 'Recipe not found');
    await this.repo.transaction(async (tx) => {
      await this.repo.updateRecipe(tx, id, { active: false });
      await this.record(tx, auth, 'supply.recipe.deactivate', id, {});
    });
    return { id, active: false };
  }

  // ---------------------------------------------------------------------------
  // Batches
  // ---------------------------------------------------------------------------

  async listBatches(q: ProductionListQueryDto, auth: AuthUser): Promise<{ data: BatchView[] }> {
    const tz = await this.repo.outletTimezone(auth.outletId);
    const to = dateInput(q.to, 'to') ? q.to! : businessDateFor(new Date(), tz, '05:00');
    const from = dateInput(q.from, 'from') ? q.from! : to;
    const rows = await this.repo.listBatches(auth.outletId, { gte: dayWindow(from, tz).start, lte: dayWindow(to, tz).end });
    return { data: await this.batchViews(rows) };
  }

  async getBatch(id: string, auth: AuthUser): Promise<BatchView> {
    const row = await this.repo.findBatch(auth.outletId, id);
    if (!row) throw apiError(404, 'BATCH_NOT_FOUND', 'Batch not found');
    const [view] = await this.batchViews([row]);
    return view;
  }

  async recordBatch(dto: ProductionBatchDto, auth: AuthUser): Promise<BatchView> {
    const multiplier = decimalInput(dto.multiplier, 'multiplier', { dp: 3, min: 0.001 }) as Dec;
    const recipe = await this.repo.findRecipe(dto.recipeId);
    if (!recipe) throw apiError(404, 'RECIPE_NOT_FOUND', 'Recipe not found');
    if (!recipe.active) throw apiError(409, 'RECIPE_INACTIVE', 'This recipe is switched off');
    const location = await this.repo.findLocation(dto.locationId);
    if (!location || location.outletId !== auth.outletId || !location.isActive) {
      throw apiError(400, 'LOCATION_INVALID', 'Choose a stock location of this outlet');
    }

    // Inputs: the recipe scaled by the multiplier, or the actuals the cook entered (a full list, items of the recipe only).
    let consumed: { stockItemId: string; qty: Dec }[];
    if (dto.inputs && dto.inputs.length > 0) {
      const inRecipe = new Set(recipe.lines.map((l) => l.stockItemId));
      const merged = new Map<string, Dec>();
      for (const i of dto.inputs) {
        if (!inRecipe.has(i.stockItemId)) {
          throw apiError(400, 'INPUT_NOT_IN_RECIPE', 'That item is not an input of this recipe', { stockItemId: i.stockItemId });
        }
        const qty = decimalInput(i.qty, 'qty', { dp: 3, min: 0 }) as Dec;
        merged.set(i.stockItemId, (merged.get(i.stockItemId) ?? ZERO).plus(qty));
      }
      consumed = [...merged.entries()].map(([stockItemId, qty]) => ({ stockItemId, qty }));
    } else {
      consumed = scaleRecipe(
        recipe.lines.map((l) => ({ stockItemId: l.stockItemId, qty: l.qty })),
        multiplier,
      );
    }
    consumed = consumed.filter((c) => c.qty.gt(0));
    if (consumed.length === 0) throw apiError(400, 'EMPTY_BATCH', 'A batch needs at least one input');

    const items = await this.itemMap([recipe.outputStockItemId, ...consumed.map((c) => c.stockItemId)]);
    const output = items.get(recipe.outputStockItemId);
    if (!output) throw apiError(404, 'STOCK_ITEM_NOT_FOUND', 'Stock item not found');
    for (const c of consumed) {
      const item = items.get(c.stockItemId);
      if (!item) throw apiError(404, 'STOCK_ITEM_NOT_FOUND', 'Stock item not found');
      if (item.isLiquor) {
        throw apiError(400, 'PRODUCTION_LIQUOR', 'Liquor cannot be used in production', { stockItemId: item.id, name: item.name });
      }
    }
    if (output.isLiquor) {
      throw apiError(400, 'PRODUCTION_LIQUOR', 'Liquor cannot be produced', { stockItemId: output.id, name: output.name });
    }

    const outputQty = recipe.outputQty.mul(multiplier).toDecimalPlaces(3, Prisma.Decimal.ROUND_HALF_UP);
    const costed = consumed.map((c) => {
      const item = items.get(c.stockItemId) as ItemRow;
      return {
        stockItemId: c.stockItemId,
        name: item.name,
        qty: c.qty,
        unitCost: item.avgCost,
        cost: c.qty.mul(item.avgCost).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP),
      };
    });
    const cost = productionCost(costed, outputQty);

    const ctx = ledgerContext(auth);
    const batchId = await this.repo.transaction(async (tx) => {
      // The stock check runs in the transaction, right before the movements.
      for (const c of costed) {
        const onHand = await this.ledger.onHand(tx, location.id, c.stockItemId);
        if (c.qty.gt(onHand)) {
          throw apiError(409, 'INSUFFICIENT_STOCK', `Only ${qty3(onHand)} of ${c.name} in ${location.name}`, {
            stockItemId: c.stockItemId,
            name: c.name,
            onHand: qty3(onHand),
          });
        }
      }
      const n = await this.docs.next(tx, auth.tenantId, 'PB');
      const batch = await this.repo.createBatch(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        locationId: location.id,
        number: nextDocNumber('PB', n),
        recipeId: recipe.id,
        multiplier,
        outputQty,
        inputs: costed.map((c) => ({
          stockItemId: c.stockItemId,
          name: c.name,
          qty: qty3(c.qty),
          unitCost: cost6(c.unitCost),
          cost: money2(c.cost),
        })) as unknown as Prisma.InputJsonValue,
        totalCost: cost.totalCost,
        unitCost: cost.unitCost,
        note: dto.note ?? null,
        createdById: auth.userId,
      });
      const movements: MovementInput[] = [
        ...costed.map(
          (c): MovementInput => ({
            locationId: location.id,
            stockItemId: c.stockItemId,
            type: 'PRODUCTION_OUT',
            qty: c.qty.neg(),
            refType: 'PRODUCTION',
            refId: batch.id,
          }),
        ),
        {
          locationId: location.id,
          stockItemId: output.id,
          type: 'PRODUCTION_IN',
          qty: outputQty,
          unitCost: cost.unitCost,
          refType: 'PRODUCTION',
          refId: batch.id,
        },
      ];
      await this.ledger.post(tx, ctx, movements);
      await this.record(tx, auth, 'supply.production.create', batch.id, {
        number: batch.number,
        output: output.name,
        outputQty: qty3(outputQty),
        totalCost: money2(cost.totalCost),
      });
      return batch.id;
    });
    publishLedgerEvents(this.realtime, ctx.events);
    return this.getBatch(batchId, auth);
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  private async parseRecipe(dto: RecipeDto): Promise<{ outputQty: Dec; lines: { stockItemId: string; qty: Dec }[] }> {
    const outputQty = decimalInput(dto.outputQty, 'outputQty', { dp: 3, min: 0.001 }) as Dec;
    const merged = new Map<string, Dec>();
    for (const l of dto.lines ?? []) {
      const qty = decimalInput(l.qty, 'qty', { dp: 3, min: 0.001 }) as Dec;
      merged.set(l.stockItemId, (merged.get(l.stockItemId) ?? ZERO).plus(qty));
    }
    if (merged.size === 0) throw apiError(400, 'RECIPE_EMPTY', 'A recipe needs at least one input');
    if (merged.has(dto.outputStockItemId)) {
      throw apiError(400, 'RECIPE_SELF_INPUT', 'A recipe cannot use its own output as an input');
    }
    const ids = [dto.outputStockItemId, ...merged.keys()];
    const items = await this.repo.findItems(ids);
    if (items.length !== new Set(ids).size || items.some((i) => !i.isActive)) {
      throw apiError(400, 'INVALID_REFERENCE', 'A stock item was not found');
    }
    const liquor = items.find((i) => i.isLiquor);
    if (liquor) {
      throw apiError(400, 'PRODUCTION_LIQUOR', 'Liquor cannot be used in production', { stockItemId: liquor.id, name: liquor.name });
    }
    return { outputQty, lines: [...merged.entries()].map(([stockItemId, qty]) => ({ stockItemId, qty })) };
  }

  private async recipeById(id: string): Promise<RecipeView> {
    const row = await this.repo.findRecipe(id);
    if (!row) throw apiError(404, 'RECIPE_NOT_FOUND', 'Recipe not found');
    const items = await this.itemMap([row.outputStockItemId, ...row.lines.map((l) => l.stockItemId)]);
    return recipeView(row, items);
  }

  private async itemMap(ids: string[]): Promise<Map<string, ItemRow>> {
    const items = await this.repo.findItems([...new Set(ids)]);
    return new Map(items.map((i) => [i.id, i]));
  }

  private async batchViews(rows: Awaited<ReturnType<SupplyRepository['listBatches']>>): Promise<BatchView[]> {
    if (rows.length === 0) return [];
    const recipes = await Promise.all([...new Set(rows.map((r) => r.recipeId))].map((id) => this.repo.findRecipe(id)));
    const recipeMap = new Map(recipes.filter((r): r is NonNullable<typeof r> => !!r).map((r) => [r.id, r]));
    const items = await this.itemMap([...recipeMap.values()].map((r) => r.outputStockItemId));
    const [locations, users] = await Promise.all([
      this.repo.findLocationsByIds([...new Set(rows.map((r) => r.locationId))]),
      this.repo.findUsers([...new Set(rows.map((r) => r.createdById))]),
    ]);
    return rows.map((r) =>
      batchView(r, {
        recipes: recipeMap,
        items,
        locations: new Map(locations.map((l) => [l.id, l.name])),
        users: new Map(users.map((u) => [u.id, userName(u)])),
      }),
    );
  }

  private record(tx: Prisma.TransactionClient, auth: AuthUser, action: string, id: string, metadata: Record<string, unknown>) {
    return this.audit.record(tx, {
      tenantId: auth.tenantId,
      actorId: auth.userId,
      action,
      entity: 'Production',
      entityId: id,
      metadata: { outletId: auth.outletId, ...metadata },
    });
  }
}
