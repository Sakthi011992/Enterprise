import { Injectable } from '@nestjs/common';
import { DeviceType, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import type { DiagLevelName, DiagSeverityName, DiagSourceName } from '../saas/saas-math';

export const SCREEN_TYPES: DeviceType[] = ['KDS', 'TV', 'KIOSK'];
export const POS_TYPES: DeviceType[] = ['POS_TABLET', 'PHONE'];
const SEVERITY_ORDER: DiagSeverityName[] = ['DEBUG', 'INFO', 'WARN', 'ERROR'];
export const severitiesFrom = (min: DiagSeverityName): DiagSeverityName[] => SEVERITY_ORDER.slice(SEVERITY_ORDER.indexOf(min));

/** Data access for diagnostics, health signals and checks. Callers pass tenantId explicitly (jobs run as system). */
@Injectable()
export class DiagnosticsRepository {
  constructor(private prisma: PrismaService) {}

  // ----------------------------------------------------------------- consent
  findConsent(tenantId: string) {
    return this.prisma.diagnosticsConsent.findUnique({ where: { tenantId } });
  }

  upsertConsent(tenantId: string, level: DiagLevelName, fullUntil: Date | null, updatedById: string | null) {
    return this.prisma.diagnosticsConsent.upsert({
      where: { tenantId },
      create: { tenantId, level, fullUntil, updatedById },
      update: { level, fullUntil, updatedById },
    });
  }

  /** FULL windows that ended: back to STANDARD. */
  resetExpiredFull(now: Date) {
    return this.prisma.diagnosticsConsent.updateMany({
      where: { level: 'FULL_DIAGNOSTIC', fullUntil: { lte: now } },
      data: { level: 'STANDARD', fullUntil: null },
    });
  }

  expiredFullTenants(now: Date) {
    return this.prisma.diagnosticsConsent.findMany({
      where: { level: 'FULL_DIAGNOSTIC', fullUntil: { lte: now } },
      select: { tenantId: true },
    });
  }

  addAudit(tenantId: string, actorId: string | null, action: string, entity: string, metadata: Record<string, unknown>) {
    return this.prisma.auditLog.create({
      data: { tenantId, actorId, action, entity, entityId: tenantId, metadata: metadata as Prisma.InputJsonValue },
    });
  }

  activeSession(tenantId: string, now: Date) {
    return this.prisma.supportSession.findFirst({
      where: { tenantId, status: 'ACTIVE', endsAt: { gt: now } },
      orderBy: { endsAt: 'desc' },
    });
  }

  endActiveSessions(tenantId: string, now: Date, endedBy: string) {
    return this.prisma.supportSession.updateMany({
      where: { tenantId, status: { in: ['ACTIVE', 'REQUESTED', 'APPROVED'] } },
      data: { status: 'ENDED', endedAt: now, endedBy },
    });
  }

  // ------------------------------------------------------------------ events
  findRecentByFingerprint(tenantId: string, fingerprint: string, since: Date) {
    return this.prisma.diagEvent.findFirst({
      where: { tenantId, fingerprint, lastSeenAt: { gte: since } },
      orderBy: { lastSeenAt: 'desc' },
    });
  }

  createEvent(data: Prisma.DiagEventUncheckedCreateInput) {
    return this.prisma.diagEvent.create({ data });
  }

  bumpEvent(id: string, now: Date, extra: { requestId?: string | null; durationMs?: number | null }) {
    return this.prisma.diagEvent.update({
      where: { id },
      data: {
        count: { increment: 1 },
        lastSeenAt: now,
        ...(extra.requestId ? { requestId: extra.requestId } : {}),
        ...(extra.durationMs != null ? { durationMs: extra.durationMs } : {}),
      },
    });
  }

  listEvents(
    tenantId: string,
    q: { since?: Date; after?: Date; minSeverity?: DiagSeverityName; deviceId?: string; outletId?: string; take: number },
  ) {
    const lastSeen: Prisma.DateTimeFilter = {};
    if (q.since) lastSeen.gte = q.since;
    if (q.after) lastSeen.gt = q.after;
    return this.prisma.diagEvent.findMany({
      where: {
        tenantId,
        ...(q.since || q.after ? { lastSeenAt: lastSeen } : {}),
        ...(q.minSeverity ? { severity: { in: severitiesFrom(q.minSeverity) } } : {}),
        ...(q.deviceId ? { deviceId: q.deviceId } : {}),
        ...(q.outletId ? { OR: [{ outletId: q.outletId }, { outletId: null }] } : {}),
      },
      orderBy: { lastSeenAt: 'desc' },
      take: q.take,
    });
  }

  /** Sum of `count` over matching events since `since` (an event row stands for `count` occurrences). */
  async sumEvents(tenantId: string, source: DiagSourceName, severity: DiagSeverityName, since: Date, outletId?: string): Promise<number> {
    const r = await this.prisma.diagEvent.aggregate({
      where: { tenantId, source, severity, lastSeenAt: { gte: since }, ...(outletId ? { outletId } : {}) },
      _sum: { count: true },
    });
    return r._sum.count ?? 0;
  }

  async sumEventsByCode(tenantId: string, code: string, since: Date): Promise<number> {
    const r = await this.prisma.diagEvent.aggregate({ where: { tenantId, code, lastSeenAt: { gte: since } }, _sum: { count: true } });
    return r._sum.count ?? 0;
  }

  deviceNames(tenantId: string, ids: string[]) {
    return this.prisma.device.findMany({ where: { tenantId, id: { in: ids } }, select: { id: true, name: true } });
  }

  // ----------------------------------------------------------------- devices
  findDevice(tenantId: string, id: string) {
    return this.prisma.device.findFirst({ where: { id, tenantId }, select: { id: true, outletId: true, isActive: true } });
  }

  updateDevice(id: string, data: { lastSeenAt: Date; appVersion?: string; mode?: string; lastErrorAt?: Date }) {
    return this.prisma.device.update({ where: { id }, data });
  }

  listDevices(tenantId: string, outletId?: string) {
    return this.prisma.device.findMany({
      where: { tenantId, isActive: true, ...(outletId ? { outletId } : {}) },
      select: { id: true, name: true, type: true, outletId: true, lastSeenAt: true, appVersion: true, mode: true },
    });
  }

  // -------------------------------------------------------------- health data
  countFailedPrintJobs(tenantId: string, since: Date, outletId?: string) {
    return this.prisma.printJob.count({ where: { tenantId, status: 'FAILED', createdAt: { gte: since }, ...(outletId ? { outletId } : {}) } });
  }

  countOfflinePrinters(tenantId: string, outletId?: string) {
    return this.prisma.printer.count({ where: { tenantId, isActive: true, lastStatus: 'OFFLINE', ...(outletId ? { outletId } : {}) } });
  }

  countFailedWhatsapp(tenantId: string, since: Date) {
    return this.prisma.queueMessage.count({ where: { tenantId, direction: 'OUT', channel: 'WHATSAPP', status: 'FAILED', updatedAt: { gte: since } } });
  }

  lastWhatsappOut(tenantId: string) {
    return this.prisma.queueMessage.findFirst({
      where: { tenantId, direction: 'OUT', channel: 'WHATSAPP', status: { in: ['SENT', 'DELIVERED', 'READ', 'FAILED'] } },
      orderBy: { updatedAt: 'desc' },
      select: { status: true, updatedAt: true, error: true },
    });
  }

  countStaleOutbox(tenantId: string, olderThan: Date) {
    return this.prisma.queueMessage.count({ where: { tenantId, direction: 'OUT', status: 'QUEUED', nextAttemptAt: { lt: olderThan } } });
  }

  countChannels(tenantId: string, outletId?: string) {
    return this.prisma.onlineChannel.count({ where: { tenantId, ...(outletId ? { outletId } : {}) } });
  }

  countStaleSyncJobs(tenantId: string, olderThan: Date, outletId?: string) {
    return this.prisma.channelSyncJob.count({
      where: { tenantId, status: 'PENDING', nextAttemptAt: { lt: olderThan }, ...(outletId ? { outletId } : {}) },
    });
  }

  countFailedSyncJobs(tenantId: string, since: Date, outletId?: string) {
    return this.prisma.channelSyncJob.count({ where: { tenantId, status: 'FAILED', updatedAt: { gte: since }, ...(outletId ? { outletId } : {}) } });
  }

  async ping(): Promise<void> {
    await this.prisma.$queryRaw`SELECT 1`;
  }

  activeTenantIds() {
    return this.prisma.tenant.findMany({ where: { isActive: true }, select: { id: true } });
  }

  // -------------------------------------------------------------------- checks
  createCheckRuns(rows: Prisma.HealthCheckRunUncheckedCreateInput[]) {
    return this.prisma.healthCheckRun.createMany({ data: rows });
  }

  recentChecks(tenantId: string, since: Date) {
    return this.prisma.healthCheckRun.findMany({ where: { tenantId, createdAt: { gte: since } }, orderBy: { createdAt: 'desc' }, take: 2000 });
  }

  // ----------------------------------------------------------------- retention
  deleteEventsBefore(before: Date) {
    return this.prisma.diagEvent.deleteMany({ where: { createdAt: { lt: before } } });
  }

  deleteChecksBefore(before: Date) {
    return this.prisma.healthCheckRun.deleteMany({ where: { createdAt: { lt: before } } });
  }

  expiredAiFiles(now: Date, createdBefore: Date, take: number) {
    return this.prisma.aiFile.findMany({
      where: { OR: [{ expiresAt: { lte: now } }, { createdAt: { lt: createdBefore } }] },
      select: { id: true, storageKey: true },
      take,
    });
  }

  deleteAiFiles(ids: string[]) {
    return this.prisma.aiFile.deleteMany({ where: { id: { in: ids } } });
  }

  // ------------------------------------------------------------------- metrics
  countOutboxPending() {
    return this.prisma.queueMessage.count({ where: { direction: 'OUT', status: 'QUEUED' } });
  }

  countSyncPending() {
    return this.prisma.channelSyncJob.count({ where: { status: 'PENDING' } });
  }

  /** Phase 11 planner: tenant action on a recent issue (Recent issues buttons). */
  findEvent(tenantId: string, id: string) {
    return this.prisma.diagEvent.findFirst({ where: { id, tenantId } });
  }

  setEventStatus(tenantId: string, id: string, status: string) {
    return this.prisma.diagEvent.updateMany({ where: { id, tenantId }, data: { status } });
  }
}
