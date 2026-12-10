import { Injectable, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { redact } from '../../common/logging/redact';
import { HealthService } from '../diagnostics/health.service';
import { PlatformAuditService } from '../platform/audit/platform-audit.service';
import { AlertService } from './alert.service';
import { CloseTicketDto, CreateTicketDto, TicketQueryDto } from './dto/support.dto';
import { SupportRepository } from './support.repository';

/** Support tickets: raised by the tenant (with a masked snapshot), worked by platform staff, closed with a message. */
@Injectable()
export class TicketsService {
  constructor(
    private repo: SupportRepository,
    private health: HealthService,
    @Optional() private audit?: PlatformAuditService,
    @Optional() private alerts?: AlertService,
  ) {}

  // ------------------------------------------------------------------- tenant
  async create(auth: AuthUser, dto: CreateTicketDto) {
    const snapshot = await this.health.snapshot(auth.tenantId, dto.outletId);
    const ticket = await this.repo.createTicket(
      {
        tenantId: auth.tenantId,
        outletId: dto.outletId ?? auth.outletId,
        deviceId: dto.deviceId ?? null,
        subject: redact(dto.subject),
        description: dto.description ? redact(dto.description) : null,
        priority: 'P3',
        status: 'OPEN',
        source: 'TENANT',
        attachments: snapshot as unknown as Prisma.InputJsonValue,
        createdById: auth.userId,
      },
      { authorKind: 'SYSTEM', body: 'Ticket raised with the last hour of masked logs, health and app versions attached.' },
    );
    return this.view(ticket);
  }

  async list(auth: AuthUser) {
    const rows = await this.repo.listTickets({ tenantId: auth.tenantId });
    return { data: rows };
  }

  async get(auth: AuthUser, id: string) {
    const t = await this.repo.findTicket(id, auth.tenantId);
    if (!t) throw apiError(404, 'TICKET_NOT_FOUND', 'Ticket not found');
    return this.view(t);
  }

  async addNote(auth: AuthUser, id: string, body: string) {
    const t = await this.repo.findTicket(id, auth.tenantId);
    if (!t) throw apiError(404, 'TICKET_NOT_FOUND', 'Ticket not found');
    if (t.status === 'CLOSED') throw apiError(409, 'TICKET_CLOSED', 'This ticket is closed');
    const note = await this.repo.createNote(id, 'TENANT', auth.userId, redact(body));
    if (t.status === 'WAITING_CUSTOMER' || t.status === 'RESOLVED') await this.repo.updateTicket(id, { status: 'IN_PROGRESS' });
    return note;
  }

  // ----------------------------------------------------------------- platform
  async platformList(q: TicketQueryDto) {
    const rows = await this.repo.listTickets({ tenantId: q.tenantId, status: q.status, priority: q.priority });
    return { data: rows };
  }

  async platformGet(id: string) {
    const t = await this.repo.findTicket(id);
    if (!t) throw apiError(404, 'TICKET_NOT_FOUND', 'Ticket not found');
    return this.view(t);
  }

  async platformNote(platformUserId: string, id: string, body: string) {
    const t = await this.repo.findTicket(id);
    if (!t) throw apiError(404, 'TICKET_NOT_FOUND', 'Ticket not found');
    const note = await this.repo.createNote(id, 'PLATFORM', platformUserId, body);
    if (t.status === 'OPEN') await this.repo.updateTicket(id, { status: 'IN_PROGRESS' });
    await this.notifyTenant(t.tenantId, `Support replied on ticket #${t.number}`, body, t.id);
    return note;
  }

  async assign(platformUserId: string, id: string, assignedToId: string | null) {
    await this.mustFind(id);
    const t = await this.repo.updateTicket(id, { assignedToId });
    await this.audit?.log({ platformUserId, tenantId: t.tenantId, action: 'SUPPORT_TICKET_ASSIGN', entity: 'ticket', entityId: id });
    return this.view(await this.mustFind(id));
  }

  async setPriority(platformUserId: string, id: string, priority: 'P1' | 'P2' | 'P3') {
    const before = await this.mustFind(id);
    await this.repo.updateTicket(id, { priority });
    await this.repo.createNote(id, 'SYSTEM', null, `Priority changed from ${before.priority} to ${priority}`);
    await this.audit?.log({ platformUserId, tenantId: before.tenantId, action: 'SUPPORT_TICKET_PRIORITY', entity: 'ticket', entityId: id, metadata: { priority } });
    return this.view(await this.mustFind(id));
  }

  async setStatus(platformUserId: string, id: string, status: 'OPEN' | 'IN_PROGRESS' | 'WAITING_CUSTOMER' | 'RESOLVED' | 'CLOSED') {
    if (status === 'CLOSED') throw apiError(400, 'USE_CLOSE', 'Close a ticket with a resolution and a message to the customer');
    const before = await this.mustFind(id);
    await this.repo.updateTicket(id, { status, closedAt: null });
    await this.audit?.log({ platformUserId, tenantId: before.tenantId, action: 'SUPPORT_TICKET_STATUS', entity: 'ticket', entityId: id, metadata: { status } });
    return this.view(await this.mustFind(id));
  }

  /** Closes the ticket and tells the tenant. */
  async close(platformUserId: string, id: string, dto: CloseTicketDto) {
    const t = await this.mustFind(id);
    if (t.status === 'CLOSED') throw apiError(409, 'TICKET_CLOSED', 'This ticket is already closed');
    await this.repo.updateTicket(id, { status: 'CLOSED', resolution: dto.resolution, customerMessage: dto.customerMessage, closedAt: new Date() });
    await this.repo.createNote(id, 'PLATFORM', platformUserId, dto.customerMessage);
    await this.notifyTenant(t.tenantId, `Ticket #${t.number} closed`, dto.customerMessage, t.id);
    await this.audit?.log({ platformUserId, tenantId: t.tenantId, action: 'SUPPORT_TICKET_CLOSE', entity: 'ticket', entityId: id });
    return this.view(await this.mustFind(id));
  }

  // --------------------------------------------------------------- automation
  /** One open auto incident per tenant; returns null when one is already open. */
  async createIncident(tenantId: string, subject: string, description: string) {
    if (await this.repo.findOpenTicketBySource(tenantId, 'AUTO_INCIDENT')) return null;
    const ticket = await this.repo.createTicket(
      { tenantId, subject, description, priority: 'P1', status: 'OPEN', source: 'AUTO_INCIDENT' },
      { authorKind: 'SYSTEM', body: description },
    );
    await this.alerts?.raise({ tenantId, kind: 'INCIDENT', severity: 'P1', title: subject, detail: description });
    return ticket;
  }

  // ------------------------------------------------------------------ helpers
  private async mustFind(id: string) {
    const t = await this.repo.findTicket(id);
    if (!t) throw apiError(404, 'TICKET_NOT_FOUND', 'Ticket not found');
    return t;
  }

  private notifyTenant(tenantId: string, title: string, body: string, ticketId: string) {
    return this.repo.createNotification({ tenantId, type: 'support', title, body: redact(body).slice(0, 500), permissionKey: 'support.manage', data: { ticketId } });
  }

  private view<T extends { number: number }>(t: T) {
    return { ...t, displayNumber: `#${t.number}` };
  }
}
