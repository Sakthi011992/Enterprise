import { Injectable } from '@nestjs/common';
import { ChangeSetKind } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { AiCreditsService } from './ai-credits.service';
import { AiFilesService } from './ai-files.service';
import { assertKind, pickSheet } from './ai-mapping.service';
import { AiRepository, NewItem } from './ai.repository';
import {
  DraftItem,
  Mapping,
  PriceRuleInput,
  StockItemExisting,
  VendorExisting,
  buildInventoryItems,
  buildMenuItems,
  buildPriceRuleItem,
  buildStaffItems,
  buildVendorItems,
  summarize,
} from './change-set-builder';
import { ItemRow, SetContext, revalidate } from './change-set-validate';
import { isValidTarget } from './mapping-rules';
import { SheetPreview } from './sheet-parser';

export const PAGE_SIZE = 100;

const KIND_TITLE: Record<string, string> = {
  MENU: 'Menu import',
  STAFF: 'Staff import',
  INVENTORY_ITEMS: 'Stock items import',
  VENDORS: 'Vendors import',
  PRICE_RULE: 'Price rule',
};

export interface BuildDto {
  kind: string;
  fileId?: string;
  sheet?: string;
  mapping?: Mapping;
  /** MENU only; default true. When false, unknown categories are issues (UNKNOWN_CATEGORY). */
  createMissingCategories?: boolean;
  /** PRICE_RULE only. */
  rule?: PriceRuleInput;
}

export interface ChangeSetSummary {
  id: string;
  kind: string;
  title: string;
  status: string;
  summary: { new: number; update: number; needsInput: number };
  createdAt: Date;
  appliedAt: Date | null;
}

const num = (v: unknown): number => (v === null || v === undefined ? 0 : Number(v));

@Injectable()
export class ChangeSetsService {
  constructor(
    private repo: AiRepository,
    private files: AiFilesService,
    private credits: AiCreditsService,
  ) {}

  /** Lookups for validating a set of this kind (also used by patch). */
  async contextFor(kind: ChangeSetKind, auth: AuthUser, createMissingCategories = true): Promise<SetContext> {
    switch (kind) {
      case 'MENU': {
        const [categories, taxClasses, products] = await Promise.all([this.repo.activeCategories(), this.repo.activeTaxClasses(), this.repo.products()]);
        return { kind, ctx: { categories, taxClasses, products, createMissingCategories } };
      }
      case 'STAFF': {
        const [personas, outlets, names, remainingUsers] = await Promise.all([
          this.repo.personas(),
          this.repo.activeOutlets(),
          TenantContext.runAsSystem(() => this.repo.userNamesAndEmails()),
          this.credits.remainingFor(auth.tenantId, 'users'),
        ]);
        return { kind, ctx: { personas, outlets, usernames: new Set(names.usernames), emails: new Set(names.emails), remainingUsers } };
      }
      case 'INVENTORY_ITEMS': {
        const rows = await this.repo.stockItems();
        const items: StockItemExisting[] = rows.map((r) => ({
          id: r.id,
          name: r.name,
          sku: r.sku,
          categoryName: r.categoryName,
          baseUnit: r.baseUnit as StockItemExisting['baseUnit'],
          packSize: num(r.packSize),
          packName: r.packName,
          purchaseUnitName: r.purchaseUnitName,
          purchaseUnitQty: num(r.purchaseUnitQty),
          costingMethod: r.costingMethod as StockItemExisting['costingMethod'],
          preferredVendorId: r.preferredVendorId,
          isLiquor: r.isLiquor,
          isKeg: r.isKeg,
          shelfLifeDays: r.shelfLifeDays,
        }));
        return { kind, ctx: { items } };
      }
      case 'VENDORS': {
        const rows = await this.repo.vendors();
        const vendors: VendorExisting[] = rows.map((v) => ({
          id: v.id,
          name: v.name,
          contactName: v.contactName,
          phone: v.phone,
          email: v.email,
          gstin: v.gstin,
          address: v.address,
          paymentTermsDays: v.paymentTermsDays,
          isActive: v.isActive,
        }));
        return { kind, ctx: { vendors } };
      }
      default: {
        const [categories, products] = await Promise.all([this.repo.activeCategories(), this.repo.products()]);
        return { kind: 'PRICE_RULE', ctx: { categories, products } };
      }
    }
  }

  async build(dto: BuildDto, auth: AuthUser, sessionId: string | null = null): Promise<ChangeSetSummary> {
    const kind = (dto.kind === 'PRICE_RULE' ? 'PRICE_RULE' : assertKind(dto.kind)) as ChangeSetKind;
    const createMissing = dto.createMissingCategories ?? true;
    const sc = await this.contextFor(kind, auth, createMissing);
    let items: DraftItem[];
    let title = KIND_TITLE[kind];
    const summaryExtra: Record<string, unknown> = {};

    if (sc.kind === 'PRICE_RULE') {
      if (!dto.rule) throw apiError(400, 'RULE_REQUIRED', 'Describe the rule');
      items = [buildPriceRuleItem(dto.rule, sc.ctx)];
      title = `Price rule: ${String(items[0].data.name)}`;
    } else {
      if (!dto.fileId || !dto.mapping) throw apiError(400, 'FILE_AND_MAPPING_REQUIRED', 'fileId and mapping are required');
      const file = await this.files.get(dto.fileId);
      const preview = pickSheet(file.sheets as unknown as SheetPreview[] | null, dto.sheet);
      const sheets = await this.files.fullSheets(file);
      const sheet = sheets.find((s) => s.name === preview.name) ?? sheets[0];
      for (const [h, t] of Object.entries(dto.mapping)) {
        if (!sheet.headers.includes(h)) throw apiError(400, 'MAPPING_HEADER_UNKNOWN', `"${h}" is not a column of this sheet`);
        if (!isValidTarget(kind as 'MENU', t)) throw apiError(400, 'MAPPING_TARGET_INVALID', `"${t}" is not a field for ${kind}`, { header: h });
      }
      switch (sc.kind) {
        case 'MENU':
          items = buildMenuItems(sheet, dto.mapping, sc.ctx);
          break;
        case 'STAFF':
          items = buildStaffItems(sheet, dto.mapping, sc.ctx);
          break;
        case 'INVENTORY_ITEMS':
          items = buildInventoryItems(sheet, dto.mapping, sc.ctx);
          break;
        default:
          items = buildVendorItems(sheet, dto.mapping, sc.ctx);
      }
      title = `${title}: ${file.name}`;
      Object.assign(summaryExtra, { fileId: file.id, sheet: sheet.name, mapping: dto.mapping });
    }
    if (kind === 'MENU') summaryExtra.createMissingCategories = createMissing;
    if (items.length === 0) throw apiError(400, 'NOTHING_TO_IMPORT', 'No rows were found to import');

    const stored: NewItem[] = items.map((i) => ({ ...i, state: i.state }));
    const summary = { ...summarize(items), newCategories: items.filter((i) => i.entity === 'category').length, ...summaryExtra };
    const cs = await this.repo.createChangeSet({
      tenantId: auth.tenantId,
      outletId: auth.outletId ?? null,
      sessionId,
      kind,
      title: title.slice(0, 200),
      summary,
      createdById: auth.userId,
      items: stored,
    });
    return this.summaryOf(cs, summarize(items));
  }

  private summaryOf(
    cs: { id: string; kind: string; title: string; status: string; createdAt: Date; appliedAt: Date | null },
    summary: { new: number; update: number; needsInput: number },
  ): ChangeSetSummary {
    return { id: cs.id, kind: cs.kind, title: cs.title, status: cs.status, summary, createdAt: cs.createdAt, appliedAt: cs.appliedAt };
  }

  async list(kind?: string) {
    const rows = await this.repo.listChangeSets(kind ? (assertKind(kind) as ChangeSetKind) : undefined);
    return rows.map((r) => ({
      id: r.id,
      kind: r.kind,
      title: r.title,
      status: r.status,
      summary: r.summary,
      createdById: r.createdById,
      createdAt: r.createdAt,
      appliedAt: r.appliedAt,
      undoneAt: r.undoneAt,
    }));
  }

  async load(id: string) {
    const cs = await this.repo.findChangeSet(id);
    if (!cs) throw apiError(404, 'CHANGE_SET_NOT_FOUND', 'Change set not found');
    return cs;
  }

  async get(id: string, filter: 'needs_input' | 'all' = 'all', page = 1) {
    const cs = await this.load(id);
    const all = await this.repo.allItems(id);
    const shown = filter === 'needs_input' ? all.filter((i) => i.state === 'NEEDS_INPUT') : all;
    const p = Math.max(1, Math.floor(page) || 1);
    const items = shown.slice((p - 1) * PAGE_SIZE, p * PAGE_SIZE).map((i) => ({
      id: i.id,
      row: i.row,
      entity: i.entity,
      action: i.action,
      targetId: i.targetId,
      data: i.data,
      issues: i.issues,
      state: i.state,
      createdId: i.createdId,
      error: i.error,
    }));
    return {
      id: cs.id,
      kind: cs.kind,
      title: cs.title,
      status: cs.status,
      summary: { ...summarize(all), newCategories: all.filter((i) => i.entity === 'category').length },
      applied: all.filter((i) => i.state === 'APPLIED' && i.entity !== 'category').length,
      createdAt: cs.createdAt,
      appliedAt: cs.appliedAt,
      undoneAt: cs.undoneAt,
      page: p,
      pageSize: PAGE_SIZE,
      total: shown.length,
      items,
    };
  }

  /** Edits one item and re-validates the whole set (duplicates and plan limits depend on the other rows). */
  async patchItem(id: string, itemId: string, dto: { data?: Record<string, unknown>; action?: string }, auth: AuthUser) {
    const cs = await this.load(id);
    if (cs.status !== 'DRAFT') throw apiError(409, 'CHANGE_SET_NOT_DRAFT', 'Only a draft can be edited');
    const target = await this.repo.findItem(id, itemId);
    if (!target) throw apiError(404, 'ITEM_NOT_FOUND', 'Item not found');
    if (target.entity === 'category') throw apiError(400, 'ITEM_NOT_EDITABLE', 'Categories follow their products');

    let action = target.action as string;
    if (dto.action !== undefined) {
      if (dto.action === 'SKIP') action = 'SKIP';
      else if (dto.action === 'CREATE' && !target.targetId) action = 'CREATE';
      else if (dto.action === 'UPDATE' && target.targetId) action = 'UPDATE';
      else throw apiError(400, 'ACTION_INVALID', `Action ${dto.action} does not fit this item`);
    }
    let data = target.data as Record<string, unknown>;
    if (dto.data) {
      data = { ...data, ...dto.data };
      if (typeof dto.data.price === 'number') delete data.priceRaw;
      if (dto.data.categoryName !== undefined && dto.data.categoryId === undefined) data.categoryId = null;
      if (dto.data.taxClassName !== undefined && dto.data.taxClassId === undefined) data.taxClassId = null;
      if (dto.data.foodType !== undefined) delete data.foodTypeRaw;
    }

    const all = await this.repo.allItems(id);
    const rows: ItemRow[] = all.map((i) =>
      i.id === itemId
        ? { ...rowOf(i), action, data }
        : rowOf(i),
    );
    const meta = cs.summary as { createMissingCategories?: boolean } | null;
    const sc = await this.contextFor(cs.kind, auth, meta?.createMissingCategories ?? true);
    const results = revalidate(sc, rows);
    const before = new Map(all.map((i) => [i.id, i]));
    const updates = results
      .filter((r) => {
        const b = before.get(r.id)!;
        return r.id === itemId || r.state !== b.state || r.issues.join() !== b.issues.join();
      })
      .map((r) => ({
        id: r.id,
        data: {
          state: r.state,
          issues: r.issues,
          ...(r.id === itemId ? { data: r.data as never, action: action as never } : {}),
        },
      }));
    if (updates.length > 0) await this.repo.updateItemsBatch(updates);

    const next = all.map((i) => {
      const r = results.find((x) => x.id === i.id);
      return r ? { ...i, state: r.state, issues: r.issues, action: i.id === itemId ? action : i.action } : i;
    });
    const summary = { ...((cs.summary as Record<string, unknown>) ?? {}), ...summarize(next) };
    await this.repo.updateChangeSet(id, { summary: summary as never });
    const item = results.find((r) => r.id === itemId)!;
    return { id: itemId, action, data: item.data, issues: item.issues, state: item.state, summary: summarize(next) };
  }
}

function rowOf(i: { id: string; row: number | null; entity: string; action: string; targetId: string | null; data: unknown; issues: string[]; state: string }): ItemRow {
  return { id: i.id, row: i.row, entity: i.entity, action: i.action, targetId: i.targetId, data: i.data as Record<string, unknown>, issues: i.issues, state: i.state };
}
