import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ModuleRef } from '@nestjs/core';
import { randomBytes } from 'crypto';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AuthRepository } from '../auth/auth.repository';
import { hashToken } from '../auth/token.util';
import { CategoriesService } from '../categories/categories.service';
import { StockItemsService } from '../inventory/stock-items.service';
import { PermissionsService } from '../personas/permissions.service';
import { PriceRulesService } from '../price-rules/price-rules.service';
import { VendorsService } from '../procurement/vendors.service';
import { ProductsService } from '../products/products.service';
import { UsersService } from '../users/users.service';
import { assertCanChange } from './ai-access';
import { AiRepository } from './ai.repository';
import { norm } from './change-set-builder';
import { revalidate } from './change-set-validate';
import { ChangeSetsService } from './change-sets.service';
import { appLink } from '../../common/helpers/app-links';

export const BATCH_SIZE = 50;
export const UNDO_WINDOW_DAYS = 30;
const INVITE_TTL_MS = 7 * 86_400_000;

export interface InviteLink {
  userId: string;
  username: string;
  name: string;
  inviteUrl: string;
  expiresAt: string;
}

interface Row {
  id: string;
  row: number | null;
  entity: string;
  action: string;
  targetId: string | null;
  data: Record<string, unknown>;
  before: Record<string, unknown> | null;
  state: string;
  createdId: string | null;
}

const errText = (e: unknown): string => {
  const r = (e as { getResponse?: () => unknown }).getResponse?.();
  if (r && typeof r === 'object') {
    const o = r as { code?: string; message?: string | string[] };
    return `${o.code ? `${o.code}: ` : ''}${Array.isArray(o.message) ? o.message.join(', ') : o.message ?? ''}`.slice(0, 300);
  }
  return ((e as Error)?.message ?? 'Unknown error').slice(0, 300);
};

const asNum = (v: unknown): number => Number(v);

/** Applies and undoes change sets through the existing domain services, as the signed-in user. */
@Injectable()
export class ChangeSetApplyService {
  constructor(
    private repo: AiRepository,
    private sets: ChangeSetsService,
    private permissions: PermissionsService,
    private products: ProductsService,
    private categories: CategoriesService,
    private users: UsersService,
    private stockItems: StockItemsService,
    private priceRules: PriceRulesService,
    private moduleRef: ModuleRef,
    private authRepo: AuthRepository,
    private config: ConfigService,
  ) {}

  /** VendorsService is not exported by ProcurementModule (Request to the planner); resolved across modules meanwhile. */
  private get vendors(): VendorsService {
    return this.moduleRef.get(VendorsService, { strict: false });
  }

  // =================================================================================================================
  // Apply
  // =================================================================================================================

  async apply(id: string, dto: { skipIssues?: boolean; createMissingCategories?: boolean }, auth: AuthUser, now: () => Date = () => new Date()) {
    const cs = await this.sets.load(id);
    if (cs.status !== 'DRAFT') throw apiError(409, 'CHANGE_SET_NOT_DRAFT', 'This change set was already applied or discarded');
    assertCanChange(this.permissions, auth, cs.kind);

    // Re-validate against today's data (plan limits and names may have changed since the preview).
    let items = await this.repo.allItems(id);
    const meta = (cs.summary as { createMissingCategories?: boolean } | null) ?? {};
    const sc = await this.sets.contextFor(cs.kind, auth, dto.createMissingCategories ?? meta.createMissingCategories ?? true);
    const re = revalidate(
      sc,
      items.map((i) => ({ id: i.id, row: i.row, entity: i.entity, action: i.action, targetId: i.targetId, data: i.data as Record<string, unknown>, issues: i.issues, state: i.state })),
    );
    const changed = re.filter((r) => {
      const b = items.find((i) => i.id === r.id)!;
      return b.state !== r.state || b.issues.join() !== r.issues.join();
    });
    if (changed.length > 0) {
      await this.repo.updateItemsBatch(changed.map((r) => ({ id: r.id, data: { state: r.state, issues: r.issues } })));
      items = await this.repo.allItems(id);
    }

    const needsInput = items.filter((i) => i.state === 'NEEDS_INPUT' && i.entity !== 'category');
    if (needsInput.length > 0 && !dto.skipIssues) {
      throw apiError(409, 'CHANGE_SET_HAS_ISSUES', 'Some rows need input. Fix them or skip rows with issues.', { needsInput: needsInput.length });
    }
    if (needsInput.length > 0) {
      for (let i = 0; i < needsInput.length; i += BATCH_SIZE) {
        await this.repo.updateItemsBatch(needsInput.slice(i, i + BATCH_SIZE).map((n) => ({ id: n.id, data: { state: 'SKIPPED' as const } })));
      }
    }

    const rows: Row[] = items.map((i) => ({
      id: i.id,
      row: i.row,
      entity: i.entity,
      action: i.action,
      targetId: i.targetId,
      data: i.data as Record<string, unknown>,
      before: (i.before as Record<string, unknown> | null) ?? null,
      state: i.state === 'NEEDS_INPUT' ? 'SKIPPED' : i.state,
      createdId: i.createdId,
    }));
    const ready = rows.filter((r) => r.state === 'READY' && r.entity !== 'category' && r.action !== 'SKIP');
    const invites: InviteLink[] = [];
    const categoryIds = new Map<string, string>();
    const categoryRows = rows.filter((r) => r.entity === 'category');
    const outcome = { applied: 0, failed: 0, failures: [] as { row: number | null; error: string }[], categoriesCreated: 0 };

    for (let start = 0; start < ready.length; start += BATCH_SIZE) {
      const batch = ready.slice(start, start + BATCH_SIZE);
      const updates: { id: string; data: Record<string, unknown> }[] = [];
      for (const item of batch) {
        try {
          const result = await this.applyItem(cs.kind, item, auth, categoryIds, categoryRows, outcome, invites, now);
          updates.push({ id: item.id, data: { state: 'APPLIED', createdId: result.createdId, before: result.before ?? undefined, error: null } });
          outcome.applied += 1;
        } catch (e) {
          outcome.failed += 1;
          outcome.failures.push({ row: item.row, error: errText(e) });
          updates.push({ id: item.id, data: { state: 'FAILED', error: errText(e) } });
        }
      }
      await this.repo.updateItemsBatch(updates as never);
    }

    // Helper categories: mark the created ones, skip the unused ones.
    const helperUpdates = categoryRows
      .filter((c) => c.state === 'READY')
      .map((c) => {
        const created = categoryIds.get(norm(String(c.data.name)));
        return { id: c.id, data: created ? { state: 'APPLIED' as const, createdId: created } : { state: 'SKIPPED' as const } };
      });
    if (helperUpdates.length > 0) await this.repo.updateItemsBatch(helperUpdates as never);

    const skipped = rows.filter((r) => r.entity !== 'category' && (r.state === 'SKIPPED' || r.action === 'SKIP')).length;
    const status = outcome.failed > 0 || skipped > 0 ? 'PARTIALLY_APPLIED' : 'APPLIED';
    const appliedAt = now();
    await this.repo.setStatus(id, status, { appliedById: auth.userId, appliedAt });
    await this.repo.audit({
      tenantId: auth.tenantId,
      actorId: auth.userId,
      action: 'ai.change_set.apply',
      entity: 'ChangeSet',
      entityId: id,
      metadata: { via: 'ai', by: auth.username, label: `via AI by ${auth.username}`, kind: cs.kind, applied: outcome.applied, failed: outcome.failed, skipped },
    });
    return {
      id,
      status,
      summary: { applied: outcome.applied, failed: outcome.failed, skipped },
      categoriesCreated: outcome.categoriesCreated,
      failures: outcome.failures.slice(0, 50),
      invites,
      inviteLinks: invites.map((i) => ({ userId: i.userId, name: i.name, url: i.inviteUrl })),
    };
  }

  private async applyItem(
    kind: string,
    item: Row,
    auth: AuthUser,
    categoryIds: Map<string, string>,
    categoryRows: Row[],
    outcome: { categoriesCreated: number },
    invites: InviteLink[],
    now: () => Date,
  ): Promise<{ createdId: string | null; before?: unknown }> {
    const d = item.data;
    switch (item.entity) {
      case 'product':
        return this.applyProduct(item, auth, categoryIds, categoryRows, outcome);
      case 'user': {
        const created = await this.users.create(
          {
            username: String(d.username),
            email: d.email ? String(d.email) : undefined,
            password: strongPassword(),
            roleName: 'USER',
            displayName: String(d.name ?? d.username).slice(0, 80),
            phone: d.phone ? String(d.phone) : undefined,
          },
          auth,
        );
        const outletId = d.outletId ? String(d.outletId) : auth.outletId;
        const personaId = d.personaId ? String(d.personaId) : created.outlets[0]?.personaId;
        if ((d.personaId || d.outletId) && personaId) {
          await this.users.setOutlets(created.id, { items: [{ outletId, personaId, isDefault: true }] }, auth);
        }
        const raw = randomBytes(32).toString('base64url');
        const expires = new Date(now().getTime() + INVITE_TTL_MS);
        await this.authRepo.createResetToken(created.id, hashToken(raw), expires);
        const base = this.config.get<string>('APP_BASE_URL', 'http://localhost:5173');
        invites.push({ userId: created.id, username: created.username, name: String(d.name ?? created.username), inviteUrl: appLink(base, `/reset-password?token=${raw}`), expiresAt: expires.toISOString() });
        return { createdId: created.id };
      }
      case 'stockItem': {
        const dto = stockItemDto(d);
        if (item.action === 'UPDATE' && item.targetId) {
          const cur = await this.repo.findStockItem(item.targetId);
          if (!cur) throw apiError(404, 'STOCK_ITEM_NOT_FOUND', 'Stock item no longer exists');
          const before = stockItemSnapshot(cur);
          await this.stockItems.update(item.targetId, dto, auth);
          return { createdId: null, before };
        }
        const created = await this.stockItems.create(dto, auth);
        return { createdId: created.id };
      }
      case 'vendor': {
        const dto = vendorDto(d);
        if (item.action === 'UPDATE' && item.targetId) {
          const cur = await this.repo.findVendor(item.targetId);
          if (!cur) throw apiError(404, 'VENDOR_NOT_FOUND', 'Vendor no longer exists');
          const before = vendorSnapshot(cur);
          await this.vendors.update(item.targetId, dto, auth);
          return { createdId: null, before };
        }
        const created = await this.vendors.create(dto, auth);
        return { createdId: created.id };
      }
      case 'priceRule': {
        const rule = await this.priceRules.create(
          {
            name: String(d.name),
            percentOff: asNum(d.percentOff),
            categoryIds: (d.categoryIds as string[]) ?? [],
            productIds: (d.productIds as string[]) ?? [],
            days: (d.days as number[]) ?? [0, 1, 2, 3, 4, 5, 6],
            startTime: String(d.startTime),
            endTime: String(d.endTime),
            outletId: d.outletScope === 'ALL' ? null : auth.outletId,
            isActive: true,
          },
          auth,
        );
        return { createdId: rule.id };
      }
      default:
        throw apiError(400, 'ENTITY_NOT_SUPPORTED', `Cannot apply ${kind}/${item.entity}`);
    }
  }

  private async ensureCategory(
    name: string,
    auth: AuthUser,
    categoryIds: Map<string, string>,
    categoryRows: Row[],
    outcome: { categoriesCreated: number },
  ): Promise<string> {
    const key = norm(name);
    const hit = categoryIds.get(key);
    if (hit) return hit;
    const created = await this.categories.create({ name: name.trim() });
    categoryIds.set(key, created.id);
    outcome.categoriesCreated += 1;
    void categoryRows;
    return created.id;
  }

  private async applyProduct(
    item: Row,
    auth: AuthUser,
    categoryIds: Map<string, string>,
    categoryRows: Row[],
    outcome: { categoriesCreated: number },
  ): Promise<{ createdId: string | null; before?: unknown }> {
    const d = item.data as {
      name: string;
      description?: string | null;
      price: number;
      categoryName?: string | null;
      categoryId?: string | null;
      taxClassId?: string | null;
      foodType?: string | null;
      variants?: { name: string; price: number }[];
    };
    const variants = d.variants ?? [];

    if (item.action === 'UPDATE' && item.targetId) {
      const snap = await this.repo.productSnapshot(item.targetId);
      if (!snap) throw apiError(404, 'PRODUCT_NOT_FOUND', 'Product no longer exists');
      const before = productSnapshot(snap);
      await this.products.update(item.targetId, {
        price: d.price,
        ...(d.description ? { description: d.description } : {}),
        ...(d.taxClassId ? { taxClassId: d.taxClassId } : {}),
        ...(d.foodType ? { foodType: d.foodType } : {}),
      });
      if (variants.length > 0) {
        const existing = snap.variants.filter((v) => v.isActive);
        const byName = new Map(variants.map((v) => [v.name.trim().toLowerCase(), v.price]));
        const merged = existing.map((v, i) => ({
          id: v.id,
          name: v.name,
          price: byName.has(v.name.trim().toLowerCase()) ? (byName.get(v.name.trim().toLowerCase()) as number) : asNum(v.price),
          isDefault: v.isDefault,
          sortOrder: v.sortOrder ?? i,
        }));
        const have = new Set(existing.map((v) => v.name.trim().toLowerCase()));
        let order = merged.length;
        for (const v of variants) if (!have.has(v.name.trim().toLowerCase())) merged.push({ id: undefined as never, name: v.name, price: v.price, isDefault: false, sortOrder: order++ });
        await this.products.setVariants(item.targetId, { items: merged });
      }
      return { createdId: null, before };
    }

    let categoryId = d.categoryId ?? null;
    if (!categoryId && d.categoryName) categoryId = await this.ensureCategory(d.categoryName, auth, categoryIds, categoryRows, outcome);
    const created = await this.products.create(
      {
        name: d.name,
        price: d.price,
        ...(d.description ? { description: d.description } : {}),
        ...(categoryId ? { categoryId } : {}),
        ...(d.taxClassId ? { taxClassId: d.taxClassId } : {}),
        ...(d.foodType ? { foodType: d.foodType } : {}),
      },
      auth,
    );
    if (variants.length > 0) {
      await this.products.setVariants(created.id, { items: variants.map((v, i) => ({ name: v.name, price: v.price, isDefault: i === 0, sortOrder: i })) });
    }
    return { createdId: created.id };
  }

  // =================================================================================================================
  // Undo
  // =================================================================================================================

  async undo(id: string, auth: AuthUser, now: () => Date = () => new Date()) {
    const cs = await this.sets.load(id);
    if (cs.status !== 'APPLIED' && cs.status !== 'PARTIALLY_APPLIED') {
      throw apiError(409, 'CHANGE_SET_NOT_APPLIED', 'Only an applied change set can be undone');
    }
    assertCanChange(this.permissions, auth, cs.kind);
    const appliedAt = cs.appliedAt ?? cs.createdAt;
    if (now().getTime() - appliedAt.getTime() > UNDO_WINDOW_DAYS * 86_400_000) {
      throw apiError(409, 'UNDO_WINDOW_PASSED', `A change set can be undone for ${UNDO_WINDOW_DAYS} days`);
    }
    const items = (await this.repo.allItems(id)).filter((i) => i.state === 'APPLIED');

    // Nothing it touched may have changed since it was applied.
    const touched = (entity: 'product' | 'category' | 'stockItem' | 'vendor' | 'user') =>
      items.filter((i) => i.entity === entity).map((i) => (i.createdId ?? i.targetId) as string);
    const conflicts: { entity: string; id: string }[] = [];
    for (const entity of ['product', 'category', 'stockItem', 'vendor', 'user'] as const) {
      const ids = touched(entity);
      const stamps = await this.repo.updatedAtMap(entity, ids);
      for (const eid of ids) {
        const at = stamps.get(eid);
        if (at && at.getTime() > appliedAt.getTime()) conflicts.push({ entity, id: eid });
      }
    }
    if (conflicts.length > 0) {
      throw apiError(409, 'CHANGE_SET_MODIFIED', 'Some of these records were changed after the import, so it cannot be undone safely', { conflicts: conflicts.slice(0, 50) });
    }

    const productCreates = items.filter((i) => i.entity === 'product' && i.action === 'CREATE' && i.createdId).map((i) => i.createdId as string);
    const withOrders = await this.repo.productIdsWithOrders(productCreates);
    const result = { undone: 0, deactivated: 0, failed: 0, failures: [] as { id: string; error: string }[] };
    const order = (e: string) => ['priceRule', 'user', 'stockItem', 'vendor', 'product', 'category'].indexOf(e);
    const sorted = [...items].sort((a, b) => order(a.entity) - order(b.entity));

    for (let start = 0; start < sorted.length; start += BATCH_SIZE) {
      const updates: { id: string; data: Record<string, unknown> }[] = [];
      for (const item of sorted.slice(start, start + BATCH_SIZE)) {
        try {
          const deactivated = await this.undoItem(item, auth, withOrders);
          if (deactivated) result.deactivated += 1;
          result.undone += 1;
          updates.push({ id: item.id, data: { state: 'UNDONE', error: null } });
        } catch (e) {
          result.failed += 1;
          result.failures.push({ id: item.id, error: errText(e) });
          updates.push({ id: item.id, data: { error: `UNDO_FAILED: ${errText(e)}` } });
        }
      }
      await this.repo.updateItemsBatch(updates as never);
    }

    const status = result.failed === 0 ? 'UNDONE' : cs.status;
    if (result.failed === 0) await this.repo.setStatus(id, 'UNDONE', { undoneById: auth.userId, undoneAt: now() });
    await this.repo.audit({
      tenantId: auth.tenantId,
      actorId: auth.userId,
      action: 'ai.change_set.undo',
      entity: 'ChangeSet',
      entityId: id,
      metadata: { via: 'ai', by: auth.username, label: `via AI by ${auth.username}`, kind: cs.kind, undone: result.undone, deactivated: result.deactivated, failed: result.failed },
    });
    return { id, status, undone: result.undone, deactivated: result.deactivated, failed: result.failed, failures: result.failures };
  }

  /** Returns true when the record was deactivated instead of removed. */
  private async undoItem(
    item: { entity: string; action: string; targetId: string | null; createdId: string | null; before: unknown },
    auth: AuthUser,
    productsWithOrders: Set<string>,
  ): Promise<boolean> {
    const before = (item.before as Record<string, unknown> | null) ?? null;
    switch (item.entity) {
      case 'product': {
        if (item.action === 'CREATE' && item.createdId) {
          if (productsWithOrders.has(item.createdId)) {
            await this.products.setStatus(item.createdId, false);
            return true;
          }
          await this.products.remove(item.createdId);
          return false;
        }
        if (item.targetId && before) {
          const b = before as { price: number; description: string | null; categoryId: string | null; taxClassId: string | null; foodType: string | null; variants: { id: string; name: string; price: number; isDefault: boolean; sortOrder: number; isActive: boolean }[] };
          await this.products.update(item.targetId, { price: b.price, description: b.description ?? undefined, taxClassId: b.taxClassId, foodType: b.foodType });
          const active = b.variants.filter((v) => v.isActive);
          if (b.variants.length > 0 || active.length === 0) {
            await this.products.setVariants(item.targetId, { items: active.map((v) => ({ id: v.id, name: v.name, price: v.price, isDefault: v.isDefault, sortOrder: v.sortOrder })) });
          }
        }
        return false;
      }
      case 'category':
        if (item.createdId) await this.categories.remove(item.createdId);
        return false;
      case 'user':
        if (item.createdId) await this.users.remove(item.createdId, auth);
        return false;
      case 'priceRule':
        if (item.createdId) await this.priceRules.remove(item.createdId);
        return false;
      case 'stockItem': {
        if (item.action === 'UPDATE' && item.targetId && before) {
          await this.stockItems.update(item.targetId, stockItemDto(before), auth);
          return false;
        }
        if (item.createdId) {
          const cur = await this.repo.findStockItem(item.createdId);
          if (cur) await this.stockItems.update(item.createdId, { ...stockItemDto(stockItemSnapshot(cur)), isActive: false }, auth);
          return true;
        }
        return false;
      }
      case 'vendor': {
        if (item.action === 'UPDATE' && item.targetId && before) {
          await this.vendors.update(item.targetId, vendorDto(before), auth);
          return false;
        }
        if (item.createdId) {
          const cur = await this.repo.findVendor(item.createdId);
          if (cur) await this.vendors.update(item.createdId, { ...vendorDto(vendorSnapshot(cur)), isActive: false }, auth);
          return true;
        }
        return false;
      }
      default:
        return false;
    }
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Mapping helpers (item data <-> service DTOs, snapshots for undo)
// ---------------------------------------------------------------------------------------------------------------------

export function strongPassword(): string {
  return `${randomBytes(18).toString('base64url')}aA1!`;
}

function stockItemDto(d: Record<string, unknown>) {
  return {
    name: String(d.name),
    ...(d.sku ? { sku: String(d.sku) } : {}),
    ...(d.categoryName ? { categoryName: String(d.categoryName) } : {}),
    baseUnit: d.baseUnit as 'ML' | 'G' | 'PC',
    packSize: asNum(d.packSize),
    packName: String(d.packName ?? 'pc'),
    purchaseUnitName: String(d.purchaseUnitName ?? 'Unit'),
    purchaseUnitQty: asNum(d.purchaseUnitQty ?? 1),
    costingMethod: (d.costingMethod ?? 'WEIGHTED_AVERAGE') as 'WEIGHTED_AVERAGE' | 'FIFO',
    preferredVendorId: (d.preferredVendorId as string | null | undefined) ?? null,
    isLiquor: Boolean(d.isLiquor),
    isKeg: Boolean(d.isKeg),
    shelfLifeDays: (d.shelfLifeDays as number | null | undefined) ?? null,
    isActive: d.isActive === undefined ? true : Boolean(d.isActive),
  };
}

function stockItemSnapshot(r: {
  name: string; sku: string | null; categoryName: string | null; baseUnit: string; packSize: unknown; packName: string; purchaseUnitName: string;
  purchaseUnitQty: unknown; costingMethod: string; preferredVendorId: string | null; isLiquor: boolean; isKeg: boolean; shelfLifeDays: number | null; isActive: boolean;
}): Record<string, unknown> {
  return {
    name: r.name, sku: r.sku, categoryName: r.categoryName, baseUnit: r.baseUnit, packSize: asNum(r.packSize), packName: r.packName,
    purchaseUnitName: r.purchaseUnitName, purchaseUnitQty: asNum(r.purchaseUnitQty), costingMethod: r.costingMethod,
    preferredVendorId: r.preferredVendorId, isLiquor: r.isLiquor, isKeg: r.isKeg, shelfLifeDays: r.shelfLifeDays, isActive: r.isActive,
  };
}

function vendorDto(d: Record<string, unknown>) {
  return {
    name: String(d.name),
    contactName: (d.contactName as string | null | undefined) ?? null,
    phone: (d.phone as string | null | undefined) ?? null,
    email: (d.email as string | null | undefined) ?? null,
    gstin: (d.gstin as string | null | undefined) ?? null,
    address: (d.address as string | null | undefined) ?? null,
    paymentTermsDays: d.paymentTermsDays === undefined ? 30 : asNum(d.paymentTermsDays),
    isActive: d.isActive === undefined ? true : Boolean(d.isActive),
  };
}

function vendorSnapshot(v: { name: string; contactName: string | null; phone: string | null; email: string | null; gstin: string | null; address: string | null; paymentTermsDays: number; isActive: boolean }): Record<string, unknown> {
  return { name: v.name, contactName: v.contactName, phone: v.phone, email: v.email, gstin: v.gstin, address: v.address, paymentTermsDays: v.paymentTermsDays, isActive: v.isActive };
}

function productSnapshot(p: {
  price: unknown; description: string | null; categoryId: string | null; taxClassId: string | null; foodType: string | null;
  variants: { id: string; name: string; price: unknown; isDefault: boolean; sortOrder: number; isActive: boolean }[];
}): Record<string, unknown> {
  return {
    price: asNum(p.price),
    description: p.description,
    categoryId: p.categoryId,
    taxClassId: p.taxClassId,
    foodType: p.foodType,
    variants: p.variants.map((v) => ({ id: v.id, name: v.name, price: asNum(v.price), isDefault: v.isDefault, sortOrder: v.sortOrder, isActive: v.isActive })),
  };
}
