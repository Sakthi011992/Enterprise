import { Injectable } from '@nestjs/common';
import { QueueEntry } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { PublicJoinDto } from './dto/queue.dto';
import { normalisePhone, partyGroup } from './queue-math';
import { QueueRateLimiter } from './queue-rate-limiter';
import { quoteFor, SEATINGS_WINDOW_MS } from './queue-view';
import { hashPhone, QueueService } from './queue.service';
import { QueueRepository } from './queue.repository';
import { isActiveStatus } from './queue.types';

/**
 * Public guest API (no login): outlet info, self join, status page and leave. Outlets are found by
 * `Outlet.code` as system; the tenant context is then set from the outlet (or from the entry).
 */
@Injectable()
export class QueuePublicService {
  constructor(
    private repo: QueueRepository,
    private config: QueueConfigService,
    private queue: QueueService,
    private limiter: QueueRateLimiter,
  ) {}

  /** GET /public/queue/:outletCode */
  async info(outletCode: string, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    const outlet = await this.outletOr404(outletCode);
    const cfg = await this.config.get(outlet.id);
    const now = new Date();
    const date = await this.queue.businessDateOf(outlet.id, now);
    const snap = await this.queue.snapshot(outlet.id, date, cfg, now);
    const areas = await this.repo.listAreas(outlet.id);
    const waitFor = (size: number) => quoteFor(size, snap.active, { now, defaultMinutesPerParty: cfg.defaultMinutesPerParty, seatings: snap.seatings }).etaMinutes;
    return {
      outletName: outlet.name,
      open: cfg.enabled && !cfg.paused,
      selfJoin: cfg.enabled && cfg.selfJoin,
      areas,
      waitByGroup: { A: waitFor(2), B: waitFor(4), C: waitFor(5) },
    };
  }

  /** POST /public/queue/:outletCode/join */
  async join(outletCode: string, dto: PublicJoinDto, ip: string) {
    this.limiter.consume('joinPerIp', ip || 'unknown');
    const outlet = await this.outletOr404(outletCode);
    const cfg = await this.config.get(outlet.id);
    if (!cfg.enabled || !cfg.selfJoin) throw apiError(403, 'SELF_JOIN_OFF', 'Joining from your phone is not available here. Please ask the host.');
    if (cfg.paused) throw apiError(403, 'QUEUE_PAUSED', 'The queue is paused, please ask the host');

    const guestName = this.queue.cleanName(dto.guestName);
    const phone = dto.phone ? normalisePhone(dto.phone.trim()) : null;
    if (!phone) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    if (dto.whatsappConsent !== true) {
      throw apiError(400, 'CONSENT_REQUIRED', 'Please agree to receive WhatsApp messages about your table');
    }

    let areaId: string | null = null;
    if (dto.areaId) {
      const area = await this.repo.findArea(dto.areaId, outlet.id);
      if (!area) throw apiError(404, 'AREA_NOT_FOUND', 'Area not found');
      areaId = area.id;
    }

    const now = new Date();
    const date = await this.queue.businessDateOf(outlet.id, now);
    const hash = hashPhone(phone);
    const existing = await this.repo.findActiveByPhoneHash(outlet.id, date, hash);
    if (existing) {
      throw apiError(409, 'ALREADY_IN_QUEUE', 'This number is already in the queue', { publicToken: existing.publicToken });
    }
    this.limiter.consume('joinPerPhone', hash);

    const { entry, position, etaMinutes } = await this.queue.createEntry(
      { guestName, phoneE164: phone, partySize: dto.partySize, areaId, notes: null, whatsappConsent: true },
      { tenantId: outlet.tenantId, outletId: outlet.id, source: 'SELF', createdById: null },
    );
    return { publicToken: entry.publicToken, token: entry.token, position, etaMinutes };
  }

  /** GET /public/queue/entry/:publicToken */
  async status(publicToken: string, ip: string) {
    this.limiter.consume('readPerIp', ip || 'unknown');
    const entry = await this.entryOr404(publicToken);
    return this.statusShape(entry);
  }

  /** POST /public/queue/entry/:publicToken/cancel. Leaving twice is fine; a seated or no-show entry cannot be cancelled. */
  async cancel(publicToken: string, ip: string) {
    this.limiter.consume('writePerIp', ip || 'unknown');
    const entry = await this.entryOr404(publicToken);
    if (entry.status === 'CANCELLED') return this.statusShape(entry);
    if (!isActiveStatus(entry.status)) {
      throw apiError(409, 'QUEUE_BAD_STATUS', 'This token can no longer be cancelled', { status: entry.status });
    }
    const fresh = await this.queue.cancelByGuest(entry.id);
    return this.statusShape(fresh);
  }

  // ---------------------------------------------------------------------------

  private async statusShape(entry: QueueEntry) {
    const outlet = await this.repo.findOutlet(entry.outletId);
    const flow = await this.queue.flowOf(entry);
    return {
      outletName: outlet?.name ?? '',
      token: entry.token,
      status: entry.status,
      position: flow?.position ?? null,
      etaMinutes: flow?.etaMinutes ?? null,
      calledAt: entry.calledAt ? entry.calledAt.toISOString() : null,
      graceUntil: entry.graceUntil ? entry.graceUntil.toISOString() : null,
      // No name or phone here: the page is reached by link and may be shared.
      partySize: entry.partySize,
      joinedAt: entry.createdAt.toISOString(),
    };
  }

  private async outletOr404(code: string) {
    const outlet = await this.repo.findOutletByCode((code ?? '').trim());
    if (!outlet) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    TenantContext.set({ tenantId: outlet.tenantId, outletId: outlet.id });
    return outlet;
  }

  private async entryOr404(publicToken: string): Promise<QueueEntry> {
    const entry = await this.repo.findEntryByPublicToken((publicToken ?? '').trim());
    if (!entry) throw apiError(404, 'QUEUE_ENTRY_NOT_FOUND', 'This token was not found');
    TenantContext.set({ tenantId: entry.tenantId, outletId: entry.outletId });
    return entry;
  }
}
