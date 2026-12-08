import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { TenantContext } from '../../common/tenancy/tenant-context';

export type TicketFilter = { tenantId?: string; status?: string; priority?: string; take?: number };
const OPEN_STATUSES = ['OPEN', 'IN_PROGRESS', 'WAITING_CUSTOMER'] as const;

/** Data access for tickets, sessions, actions and the support console. Callers pass tenantId explicitly. */
@Injectable()
export class SupportRepository {
  constructor(private prisma: PrismaService) {}

  // ------------------------------------------------------------------ tickets
  /** Global ticket number = max + 1 inside one transaction (retried when two writers collide on the unique). */
  async createTicket(data: Omit<Prisma.SupportTicketUncheckedCreateInput, 'number'>, firstNote?: { body: string; authorKind: string; authorId?: string | null }) {
    return TenantContext.runAsSystem(async () => {
      let lastError: unknown;
      for (let attempt = 0; attempt < 4; attempt++) {
        try {
          return await this.prisma.$transaction(async (tx) => {
            const max = await tx.supportTicket.aggregate({ _max: { number: true } });
            const ticket = await tx.supportTicket.create({ data: { ...data, number: (max._max.number ?? 4820) + 1 } });
            if (firstNote) {
              await tx.supportTicketNote.create({
                data: { ticketId: ticket.id, authorKind: firstNote.authorKind, authorId: firstNote.authorId ?? null, body: firstNote.body },
              });
            }
            return ticket;
          });
        } catch (e) {
          lastError = e;
          if ((e as { code?: string }).code !== 'P2002') throw e;
        }
      }
      throw lastError;
    });
  }

  findOpenTicketBySource(tenantId: string, source: string) {
    return this.prisma.supportTicket.findFirst({ where: { tenantId, source, status: { in: [...OPEN_STATUSES] } }, select: { id: true, number: true } });
  }

  listTickets(f: TicketFilter) {
    return this.prisma.supportTicket.findMany({
      where: {
        ...(f.tenantId ? { tenantId: f.tenantId } : {}),
        ...(f.status ? { status: f.status as never } : {}),
        ...(f.priority ? { priority: f.priority as never } : {}),
      },
      select: {
        id: true, tenantId: true, number: true, subject: true, priority: true, status: true, source: true, outletId: true,
        deviceId: true, assignedToId: true, createdAt: true, updatedAt: true, closedAt: true,
      },
      orderBy: [{ createdAt: 'desc' }],
      take: f.take ?? 100,
    });
  }

  findTicket(id: string, tenantId?: string) {
    return this.prisma.supportTicket.findFirst({ where: { id, ...(tenantId ? { tenantId } : {}) }, include: { notes: { orderBy: { createdAt: 'asc' } } } });
  }

  updateTicket(id: string, data: Prisma.SupportTicketUncheckedUpdateInput) {
    return this.prisma.supportTicket.update({ where: { id }, data });
  }

  createNote(ticketId: string, authorKind: string, authorId: string | null, body: string) {
    return this.prisma.supportTicketNote.create({ data: { ticketId, authorKind, authorId, body } });
  }

  // ----------------------------------------------------------------- sessions
  createSession(data: Prisma.SupportSessionUncheckedCreateInput) {
    return this.prisma.supportSession.create({ data });
  }

  findSession(id: string, tenantId?: string) {
    return this.prisma.supportSession.findFirst({ where: { id, ...(tenantId ? { tenantId } : {}) } });
  }

  openSessionFor(tenantId: string) {
    return this.prisma.supportSession.findFirst({ where: { tenantId, status: { in: ['REQUESTED', 'ACTIVE'] } } });
  }

  listSessions(f: { tenantId?: string; status?: string; take?: number }) {
    return this.prisma.supportSession.findMany({
      where: { ...(f.tenantId ? { tenantId: f.tenantId } : {}), ...(f.status ? { status: f.status as never } : {}) },
      orderBy: { createdAt: 'desc' },
      take: f.take ?? 100,
    });
  }

  updateSession(id: string, data: Prisma.SupportSessionUncheckedUpdateInput) {
    return this.prisma.supportSession.update({ where: { id }, data });
  }

  expireActive(now: Date) {
    return this.prisma.supportSession.updateMany({ where: { status: 'ACTIVE', endsAt: { lte: now } }, data: { status: 'EXPIRED', endedAt: now, endedBy: 'SYSTEM' } });
  }

  expireRequested(olderThan: Date, now: Date) {
    return this.prisma.supportSession.updateMany({
      where: { status: 'REQUESTED', createdAt: { lt: olderThan } },
      data: { status: 'EXPIRED', endedAt: now, endedBy: 'SYSTEM' },
    });
  }

  // ------------------------------------------------------------------ actions
  createAction(data: Prisma.SupportActionUncheckedCreateInput) {
    return this.prisma.supportAction.create({ data });
  }

  listActions(tenantId: string, take: number) {
    return this.prisma.supportAction.findMany({ where: { tenantId }, orderBy: { createdAt: 'desc' }, take });
  }

  upsertTenantFlag(tenantId: string, flagKey: string, enabled: boolean, reason: string, setById: string) {
    return this.prisma.tenantFlag.upsert({
      where: { tenantId_flagKey: { tenantId, flagKey } },
      create: { tenantId, flagKey, enabled, reason, setById },
      update: { enabled, reason, setById },
    });
  }

  tenantOutletIds(tenantId: string) {
    return this.prisma.outlet.findMany({ where: { tenantId, isActive: true }, select: { id: true } });
  }

  findDevice(tenantId: string, id: string) {
    return this.prisma.device.findFirst({ where: { id, tenantId }, select: { id: true, outletId: true, name: true } });
  }

  clearPrintQueue(tenantId: string, outletIds: string[], now: Date) {
    return this.prisma.printJob.updateMany({
      where: { tenantId, outletId: { in: outletIds }, status: { in: ['QUEUED', 'SENT'] } },
      data: { status: 'FAILED', error: 'Cleared by support', doneAt: now },
    });
  }

  /** An active admin of the tenant with an outlet assignment, for "view as tenant". Prefers the session's outlet. */
  findImpersonationTarget(tenantId: string, outletId?: string) {
    return this.prisma.userOutlet.findFirst({
      where: {
        persona: { key: 'admin', tenantId },
        user: { tenantId, isActive: true, deletedAt: null },
        outlet: { tenantId, isActive: true, ...(outletId ? { id: outletId } : {}) },
      },
      include: { user: true, persona: true },
      orderBy: { createdAt: 'asc' },
    });
  }

  // ------------------------------------------------------------- notifications
  createNotification(data: { tenantId: string; type: string; title: string; body?: string; permissionKey?: string; userId?: string; data?: Record<string, unknown> }) {
    return this.prisma.notification.create({
      data: { ...data, data: data.data as Prisma.InputJsonValue | undefined },
    });
  }

  // --------------------------------------------------------------- access log
  consentAudit(tenantId: string, take: number) {
    return this.prisma.auditLog.findMany({ where: { tenantId, entity: 'diagnostics_consent' }, orderBy: { createdAt: 'desc' }, take });
  }

  platformViews(tenantId: string, take: number) {
    return this.prisma.platformAuditLog.findMany({
      where: { tenantId, action: { in: ['SUPPORT_LOGS_VIEW', 'SUPPORT_VIEW_AS', 'SUPPORT_TENANT_VIEW'] } },
      orderBy: { createdAt: 'desc' },
      take,
    });
  }

  platformUserNames(ids: string[]) {
    return this.prisma.platformUser.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
  }

  // ----------------------------------------------------------- console panels
  tenants() {
    return this.prisma.tenant.findMany({ where: { isActive: true }, select: { id: true, name: true, slug: true }, orderBy: { name: 'asc' } });
  }

  tenant(id: string) {
    return this.prisma.tenant.findUnique({ where: { id }, select: { id: true, name: true, slug: true, isActive: true } });
  }

  subscriptions() {
    return this.prisma.subscription.findMany({ select: { tenantId: true, status: true, plan: { select: { key: true, name: true, version: true } } } });
  }

  subscriptionOf(tenantId: string) {
    return this.prisma.subscription.findFirst({ where: { tenantId }, select: { tenantId: true, status: true, plan: { select: { key: true, name: true, version: true } } } });
  }

  consents() {
    return this.prisma.diagnosticsConsent.findMany({ select: { tenantId: true, level: true } });
  }

  async openTicketCounts(): Promise<{ tenantId: string; open: number; p1: number }[]> {
    const rows = await this.prisma.supportTicket.findMany({ where: { status: { in: [...OPEN_STATUSES] } }, select: { tenantId: true, priority: true } });
    const m = new Map<string, { tenantId: string; open: number; p1: number }>();
    for (const r of rows) {
      const e = m.get(r.tenantId) ?? { tenantId: r.tenantId, open: 0, p1: 0 };
      e.open += 1;
      if (r.priority === 'P1') e.p1 += 1;
      m.set(r.tenantId, e);
    }
    return [...m.values()];
  }

  async errorCountsSince(since: Date): Promise<{ tenantId: string; errors: number }[]> {
    const rows = await this.prisma.diagEvent.groupBy({ by: ['tenantId'], where: { severity: 'ERROR', lastSeenAt: { gte: since } }, _sum: { count: true } });
    return rows.map((r) => ({ tenantId: r.tenantId, errors: r._sum.count ?? 0 }));
  }

  devicesOf(tenantId: string) {
    return this.prisma.device.findMany({ where: { tenantId, isActive: true }, select: { id: true, name: true, lastSeenAt: true, appVersion: true, type: true } });
  }

  staleSyncJobs(tenantId: string, olderThan: Date) {
    return this.prisma.channelSyncJob.count({ where: { tenantId, status: 'PENDING', nextAttemptAt: { lt: olderThan } } });
  }

  // ----------------------------------------------------------------- incidents
  activeTenantIds() {
    return this.prisma.tenant.findMany({ where: { isActive: true }, select: { id: true } });
  }
}
