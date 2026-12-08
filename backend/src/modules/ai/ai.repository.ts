import { Injectable } from '@nestjs/common';
import { ChangeItemState, ChangeSetKind, ChangeSetStatus, OrderStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

const COUNTED: OrderStatus[] = [OrderStatus.PAID, OrderStatus.CLOSED];
const json = (v: unknown) => v as Prisma.InputJsonValue;

export interface NewItem {
  row: number | null;
  entity: string;
  action: 'CREATE' | 'UPDATE' | 'SKIP';
  targetId: string | null;
  data: Record<string, unknown>;
  issues: string[];
  state: ChangeItemState;
}

/** Data access for the AI module. Domain writes (apply/undo) never come through here; they use the domain services. */
@Injectable()
export class AiRepository {
  constructor(private prisma: PrismaService) {}

  // ---- sessions and messages -------------------------------------------------------------------------------------

  createSession(data: { tenantId: string; userId: string; outletId: string | null; title: string | null }) {
    return this.prisma.aiSession.create({ data });
  }

  listSessions(userId: string) {
    return this.prisma.aiSession.findMany({ where: { userId }, orderBy: { updatedAt: 'desc' }, take: 50 });
  }

  findSession(id: string, userId: string) {
    return this.prisma.aiSession.findFirst({ where: { id, userId } });
  }

  touchSession(id: string, title?: string) {
    return this.prisma.aiSession.update({ where: { id }, data: { ...(title ? { title } : {}), updatedAt: new Date() } });
  }

  createMessage(data: { sessionId: string; role: 'USER' | 'ASSISTANT' | 'TOOL'; content: string; attachments?: unknown; changeSetId?: string | null; credits?: number }) {
    return this.prisma.aiMessage.create({
      data: {
        sessionId: data.sessionId,
        role: data.role,
        content: data.content,
        ...(data.attachments !== undefined ? { attachments: json(data.attachments) } : {}),
        changeSetId: data.changeSetId ?? null,
        credits: data.credits ?? 0,
      },
    });
  }

  listMessages(sessionId: string) {
    return this.prisma.aiMessage.findMany({ where: { sessionId }, orderBy: { createdAt: 'asc' } });
  }

  // ---- files -----------------------------------------------------------------------------------------------------

  createFile(data: { tenantId: string; userId: string; name: string; mime: string; size: number; storageKey: string; sheets: unknown; expiresAt: Date }) {
    return this.prisma.aiFile.create({ data: { ...data, sheets: data.sheets === null ? Prisma.JsonNull : json(data.sheets) } });
  }

  findFile(id: string) {
    return this.prisma.aiFile.findFirst({ where: { id } });
  }

  findFiles(ids: string[]) {
    return this.prisma.aiFile.findMany({ where: { id: { in: ids } } });
  }

  /** Cross-tenant: callers run it under TenantContext.runAsSystem (a cleanup job). */
  findExpiredFiles(now: Date) {
    return this.prisma.aiFile.findMany({ where: { expiresAt: { lte: now } } });
  }

  deleteFile(id: string) {
    return this.prisma.aiFile.deleteMany({ where: { id } });
  }

  // ---- mapping profiles ------------------------------------------------------------------------------------------

  findProfile(kind: ChangeSetKind, headerSignature: string) {
    return this.prisma.columnMappingProfile.findFirst({ where: { kind, headerSignature } });
  }

  upsertProfile(data: { tenantId: string; kind: ChangeSetKind; name: string; headerSignature: string; mapping: unknown }) {
    return this.prisma.columnMappingProfile.upsert({
      where: { tenantId_kind_headerSignature: { tenantId: data.tenantId, kind: data.kind, headerSignature: data.headerSignature } },
      create: { ...data, mapping: json(data.mapping) },
      update: { name: data.name, mapping: json(data.mapping) },
    });
  }

  // ---- change sets -----------------------------------------------------------------------------------------------

  createChangeSet(data: {
    tenantId: string;
    outletId: string | null;
    sessionId: string | null;
    kind: ChangeSetKind;
    title: string;
    summary: unknown;
    createdById: string;
    items: NewItem[];
  }) {
    const { items, summary, ...rest } = data;
    return this.prisma.$transaction(async (tx) => {
      const cs = await tx.changeSet.create({ data: { ...rest, summary: json(summary) } as Prisma.ChangeSetUncheckedCreateInput });
      if (items.length > 0) {
        await tx.changeSetItem.createMany({
          data: items.map((i) => ({
            changeSetId: cs.id,
            row: i.row,
            entity: i.entity,
            action: i.action,
            targetId: i.targetId,
            data: json(i.data),
            issues: i.issues,
            state: i.state,
          })),
        });
      }
      return cs;
    });
  }

  listChangeSets(kind?: ChangeSetKind) {
    return this.prisma.changeSet.findMany({ where: kind ? { kind } : {}, orderBy: { createdAt: 'desc' }, take: 100 });
  }

  findChangeSet(id: string) {
    return this.prisma.changeSet.findFirst({ where: { id } });
  }

  updateChangeSet(id: string, data: Prisma.ChangeSetUncheckedUpdateInput) {
    return this.prisma.changeSet.update({ where: { id }, data });
  }

  allItems(changeSetId: string) {
    return this.prisma.changeSetItem.findMany({ where: { changeSetId }, orderBy: [{ row: 'asc' }, { id: 'asc' }] });
  }

  findItem(changeSetId: string, id: string) {
    return this.prisma.changeSetItem.findFirst({ where: { id, changeSetId } });
  }

  updateItem(id: string, data: Prisma.ChangeSetItemUncheckedUpdateInput) {
    return this.prisma.changeSetItem.update({ where: { id }, data });
  }

  /** One transaction for a batch of item state updates. */
  updateItemsBatch(updates: { id: string; data: Prisma.ChangeSetItemUncheckedUpdateInput }[]) {
    return this.prisma.$transaction(updates.map((u) => this.prisma.changeSetItem.update({ where: { id: u.id }, data: u.data })));
  }

  async setStatus(id: string, status: ChangeSetStatus, extra: Prisma.ChangeSetUncheckedUpdateInput = {}) {
    return this.prisma.changeSet.update({ where: { id }, data: { status, ...extra } });
  }

  audit(row: { tenantId: string; actorId: string; action: string; entity: string; entityId: string; metadata: unknown }) {
    return this.prisma.auditLog.create({ data: { ...row, metadata: json(row.metadata) } });
  }

  // ---- lookups for building and validating -----------------------------------------------------------------------

  activeCategories() {
    return this.prisma.category.findMany({ where: { isActive: true }, select: { id: true, name: true } });
  }

  activeTaxClasses() {
    return this.prisma.taxClass.findMany({ where: { isActive: true }, select: { id: true, name: true, code: true } });
  }

  products() {
    return this.prisma.product.findMany({ where: { deletedAt: null }, select: { id: true, name: true } });
  }

  personas() {
    return this.prisma.persona.findMany({ select: { id: true, key: true, name: true } });
  }

  activeOutlets() {
    return this.prisma.outlet.findMany({ where: { isActive: true }, select: { id: true, name: true } });
  }

  /** Usernames are unique across tenants, so this looks beyond the tenant filter. */
  async userNamesAndEmails(): Promise<{ usernames: string[]; emails: string[] }> {
    const rows = await this.prisma.user.findMany({ select: { username: true, email: true } });
    return { usernames: rows.map((r) => r.username.toLowerCase()), emails: rows.flatMap((r) => (r.email ? [r.email.toLowerCase()] : [])) };
  }

  activeUserCount() {
    return this.prisma.user.count({ where: { deletedAt: null, isActive: true } });
  }

  stockItems() {
    return this.prisma.stockItem.findMany({ where: { isActive: true } });
  }

  vendors() {
    return this.prisma.vendor.findMany();
  }

  // ---- apply / undo support --------------------------------------------------------------------------------------

  productSnapshot(id: string) {
    return this.prisma.product.findFirst({
      where: { id, deletedAt: null },
      include: { variants: { orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }] } },
    });
  }

  /** Product ids (of `ids`) that appear on any order line. */
  async productIdsWithOrders(ids: string[]): Promise<Set<string>> {
    if (ids.length === 0) return new Set();
    const rows = await this.prisma.orderItem.findMany({ where: { productId: { in: ids } }, select: { productId: true }, distinct: ['productId'] });
    return new Set(rows.flatMap((r) => (r.productId ? [r.productId] : [])));
  }

  /** updatedAt per id, to detect "changed since the change set was applied". Missing = deleted. */
  async updatedAtMap(entity: 'product' | 'category' | 'stockItem' | 'vendor' | 'user', ids: string[]): Promise<Map<string, Date>> {
    if (ids.length === 0) return new Map();
    const where = { id: { in: ids } };
    const select = { id: true, updatedAt: true };
    let rows: { id: string; updatedAt: Date }[];
    switch (entity) {
      case 'product':
        rows = await this.prisma.product.findMany({ where, select });
        break;
      case 'category':
        rows = await this.prisma.category.findMany({ where, select });
        break;
      case 'stockItem':
        rows = await this.prisma.stockItem.findMany({ where, select });
        break;
      case 'vendor':
        rows = await this.prisma.vendor.findMany({ where, select });
        break;
      default:
        rows = await this.prisma.user.findMany({ where, select });
    }
    return new Map(rows.map((r) => [r.id, r.updatedAt]));
  }

  priceRuleExists(id: string) {
    return this.prisma.priceRule.findFirst({ where: { id }, select: { id: true } });
  }

  findStockItem(id: string) {
    return this.prisma.stockItem.findFirst({ where: { id } });
  }

  findVendor(id: string) {
    return this.prisma.vendor.findFirst({ where: { id } });
  }

  async creditsUsed(tenantId: string, period: string): Promise<number> {
    const row = await this.prisma.usageMeter.findFirst({ where: { tenantId, key: 'ai_credits', period } });
    return row?.used ?? 0;
  }

  // ---- checklist -------------------------------------------------------------------------------------------------

  async checklistCounts(outletId: string) {
    const [products, taxClasses, users, tables, printers, paymentMethods, logos] = await Promise.all([
      this.prisma.product.count({ where: { deletedAt: null, isActive: true } }),
      this.prisma.taxClass.count({ where: { isActive: true } }),
      this.prisma.user.count({ where: { deletedAt: null, isActive: true } }),
      this.prisma.diningTable.count({ where: { outletId, isActive: true } }),
      this.prisma.printer.count({ where: { outletId, isActive: true } }),
      this.prisma.paymentMethodConfig.count({ where: { enabled: true } }),
      this.prisma.brandLogo.count(),
    ]);
    return { products, taxClasses, users, tables, printers, paymentMethods, logos };
  }

  // ---- insights --------------------------------------------------------------------------------------------------

  outlet(id: string) {
    return this.prisma.outlet.findFirst({ where: { id }, select: { id: true, name: true, timezone: true } });
  }

  findInsight(outletId: string, date: Date, kind: string) {
    return this.prisma.aiInsight.findFirst({ where: { outletId, date, kind } });
  }

  upsertInsight(data: { tenantId: string; outletId: string; date: Date; kind: string; text: string; facts: unknown; byAi: boolean }) {
    return this.prisma.aiInsight.upsert({
      where: { outletId_date_kind: { outletId: data.outletId, date: data.date, kind: data.kind } },
      create: { ...data, facts: json(data.facts) },
      update: { text: data.text, facts: json(data.facts), byAi: data.byAi },
    });
  }

  paidOrders(outletId: string, start: Date, end: Date) {
    return this.prisma.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end }, status: { in: COUNTED } },
      select: { id: true, createdAt: true, subtotal: true, discountTotal: true, grandTotal: true, covers: true },
    });
  }

  voidedOrders(outletId: string, start: Date, end: Date) {
    return this.prisma.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end }, status: OrderStatus.VOID },
      select: { grandTotal: true },
    });
  }

  soldItems(outletId: string, start: Date, end: Date) {
    return this.prisma.orderItem.findMany({
      where: { productId: { not: null }, voidedAt: null, order: { outletId, createdAt: { gte: start, lt: end }, status: { in: COUNTED } } },
      select: { productId: true, productName: true, quantity: true, order: { select: { createdAt: true } } },
    });
  }

  async stockOutNames(outletId: string): Promise<string[]> {
    const rows = await this.prisma.productOutlet.findMany({ where: { outletId, is86: true }, select: { productId: true }, take: 10 });
    if (rows.length === 0) return [];
    const products = await this.prisma.product.findMany({ where: { id: { in: rows.map((r) => r.productId) } }, select: { name: true } });
    return products.map((p) => p.name);
  }

  productNames(ids: string[]) {
    return this.prisma.product.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
  }
}
