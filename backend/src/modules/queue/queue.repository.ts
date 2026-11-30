import { Injectable } from '@nestjs/common';
import { Prisma, QueueEntry, QueueStatus } from '@prisma/client';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { PrismaService } from '../../prisma/prisma.service';
import { ACTIVE_STATUSES } from './queue.types';
import { Seating } from './queue-view';

type Db = Prisma.TransactionClient;

/** Data access for the walk-in queue. Only this class touches Prisma for queue entries and messages. */
@Injectable()
export class QueueRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  // ---- outlet, areas, tables, tabs ---------------------------------------------------------

  findOutlet(outletId: string) {
    return this.prisma.outlet.findFirst({
      where: { id: outletId },
      select: { id: true, tenantId: true, name: true, code: true, timezone: true, isActive: true },
    });
  }

  /** Public routes have no tenant yet, so the lookup runs as system. */
  findOutletByCode(code: string) {
    return TenantContext.runAsSystem(() =>
      this.prisma.outlet.findFirst({
        where: { code, isActive: true },
        select: { id: true, tenantId: true, name: true, code: true, timezone: true, isActive: true },
      }),
    );
  }

  listAreas(outletId: string) {
    return this.prisma.area.findMany({
      where: { outletId, isActive: true },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      select: { id: true, name: true },
    });
  }

  findArea(id: string, outletId: string) {
    return this.prisma.area.findFirst({ where: { id, outletId, isActive: true }, select: { id: true, name: true } });
  }

  areasByIds(ids: string[]) {
    return ids.length
      ? this.prisma.area.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } })
      : Promise.resolve([] as { id: string; name: string }[]);
  }

  tablesByIds(ids: string[]) {
    return ids.length
      ? this.prisma.diningTable.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } })
      : Promise.resolve([] as { id: string; name: string }[]);
  }

  /** One table with its area, for the match suggestion. Not tenant-filtered by outlet: the id is enough. */
  findTableWithArea(id: string) {
    return this.prisma.diningTable.findFirst({
      where: { id, isActive: true },
      select: { id: true, tenantId: true, outletId: true, name: true, seats: true, areaId: true, status: true, mergedIntoId: true, area: { select: { id: true, name: true } } },
    });
  }

  freeTables(outletId: string) {
    return this.prisma.diningTable.findMany({
      where: { outletId, isActive: true, status: 'FREE', mergedIntoId: null },
      orderBy: { name: 'asc' },
      select: { id: true, name: true, seats: true, areaId: true, area: { select: { id: true, name: true } } },
    });
  }

  findTab(id: string, outletId: string) {
    return this.prisma.barTab.findFirst({
      where: { id, outletId },
      select: { id: true, number: true, orderId: true, status: true, tableId: true, linkType: true },
    });
  }

  tabsByIds(ids: string[]) {
    return ids.length
      ? this.prisma.barTab.findMany({ where: { id: { in: ids } }, select: { id: true, number: true } })
      : Promise.resolve([] as { id: string; number: string }[]);
  }

  // ---- entries ---------------------------------------------------------------------------

  entriesForDate(outletId: string, businessDate: Date, db: Db = this.prisma): Promise<QueueEntry[]> {
    return db.queueEntry.findMany({ where: { outletId, businessDate }, orderBy: { createdAt: 'asc' } });
  }

  activeEntries(outletId: string, businessDate: Date, db: Db = this.prisma): Promise<QueueEntry[]> {
    return db.queueEntry.findMany({
      where: { outletId, businessDate, status: { in: ACTIVE_STATUSES } },
      orderBy: { createdAt: 'asc' },
    });
  }

  findEntry(id: string, outletId?: string, db: Db = this.prisma): Promise<QueueEntry | null> {
    return db.queueEntry.findFirst({ where: { id, ...(outletId ? { outletId } : {}) } });
  }

  /** Public status page: the token is the only key, so the lookup runs as system. */
  findEntryByPublicToken(publicToken: string): Promise<QueueEntry | null> {
    return TenantContext.runAsSystem(() => this.prisma.queueEntry.findFirst({ where: { publicToken } }));
  }

  findActiveByPhoneHash(outletId: string, businessDate: Date, phoneHash: string): Promise<QueueEntry | null> {
    return this.prisma.queueEntry.findFirst({
      where: { outletId, businessDate, phoneHash, status: { in: ACTIVE_STATUSES } },
      orderBy: { createdAt: 'desc' },
    });
  }

  /** Active entry already linked to this tab (a tab can serve one entry). */
  findActiveByTab(tabId: string): Promise<QueueEntry | null> {
    return this.prisma.queueEntry.findFirst({ where: { tabId, status: { in: ACTIVE_STATUSES } } });
  }

  async tokensFor(db: Db, outletId: string, businessDate: Date): Promise<string[]> {
    const rows = await db.queueEntry.findMany({ where: { outletId, businessDate }, select: { token: true } });
    return rows.map((r) => r.token);
  }

  createEntry(db: Db, data: Prisma.QueueEntryUncheckedCreateInput): Promise<QueueEntry> {
    return db.queueEntry.create({ data });
  }

  updateEntry(id: string, data: Prisma.QueueEntryUncheckedUpdateInput, db: Db = this.prisma): Promise<QueueEntry> {
    return db.queueEntry.update({ where: { id }, data });
  }

  /** Compare-and-set on the status: returns 1 when this caller made the change, 0 when somebody else did. */
  async transition(db: Db, id: string, from: QueueStatus[], data: Prisma.QueueEntryUncheckedUpdateInput): Promise<number> {
    const res = await db.queueEntry.updateMany({ where: { id, status: { in: from } }, data });
    return res.count;
  }

  /** Moves graceUntil once (a "5 MIN" reply). Returns 1 when this caller made the change. */
  async extendGrace(id: string, graceUntil: Date): Promise<number> {
    const res = await this.prisma.queueEntry.updateMany({
      where: { id, status: 'CALLED', graceExtended: false },
      data: { graceUntil, graceExtended: true, graceAlertedAt: null },
    });
    return res.count;
  }

  /** Seatings (any group) since `since`, for the ETA rate. */
  async recentSeatings(outletId: string, since: Date, db: Db = this.prisma): Promise<Seating[]> {
    const rows = await db.queueEntry.findMany({
      where: { outletId, status: 'SEATED', seatedAt: { gte: since } },
      select: { partySize: true, seatedAt: true },
    });
    return rows.flatMap((r) => (r.seatedAt ? [{ partySize: r.partySize, seatedAt: r.seatedAt }] : []));
  }

  // ---- messages --------------------------------------------------------------------------

  /** Latest OUT message of each entry. */
  async lastMessages(entryIds: string[]) {
    if (!entryIds.length) return new Map<string, { kind: string | null; status: string; channel: string }>();
    const rows = await this.prisma.queueMessage.findMany({
      where: { entryId: { in: entryIds }, direction: 'OUT' },
      orderBy: { createdAt: 'desc' },
      select: { entryId: true, kind: true, status: true, channel: true },
    });
    const out = new Map<string, { kind: string | null; status: string; channel: string }>();
    for (const r of rows) {
      if (r.entryId && !out.has(r.entryId)) out.set(r.entryId, { kind: r.kind, status: r.status, channel: r.channel });
    }
    return out;
  }

  listMessages(entryId: string) {
    return this.prisma.queueMessage.findMany({
      where: { entryId },
      orderBy: { createdAt: 'asc' },
      select: { id: true, direction: true, channel: true, kind: true, body: true, status: true, createdAt: true },
    });
  }

  // ---- jobs ------------------------------------------------------------------------------

  /** CALLED entries across all tenants (the job runs as system). */
  calledEntries(): Promise<QueueEntry[]> {
    return this.prisma.queueEntry.findMany({ where: { status: 'CALLED' } });
  }

  /** Sets graceAlertedAt once. Returns 1 when this caller won. */
  async markGraceAlerted(id: string, at: Date): Promise<number> {
    const res = await this.prisma.queueEntry.updateMany({
      where: { id, status: 'CALLED', graceAlertedAt: null },
      data: { graceAlertedAt: at },
    });
    return res.count;
  }

  /** Blanks phone numbers older than the cutoff on entries and on their messages. */
  async blankOldPhones(cutoff: Date): Promise<{ entries: number; messages: number }> {
    const e = await this.prisma.queueEntry.updateMany({
      where: { createdAt: { lt: cutoff }, OR: [{ phoneE164: { not: null } }, { phoneHash: { not: null } }] },
      data: { phoneE164: null, phoneHash: null },
    });
    const m = await this.prisma.queueMessage.updateMany({
      where: { createdAt: { lt: cutoff }, toE164: { not: null } },
      data: { toE164: null },
    });
    return { entries: e.count, messages: m.count };
  }
}
