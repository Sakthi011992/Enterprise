import { Injectable } from '@nestjs/common';
import { Prisma, QueueEntry, QueueMessageKind, Reservation } from '@prisma/client';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { QueueMessagingRepository } from './queue-messaging.repository';
import { reservationStatusUrl } from '../reservations/reservation-vars';
import { renderTemplate } from './queue-templates';

export function statusUrlFor(publicToken: string): string {
  const base = (process.env.GUEST_APP_BASE_URL ?? 'http://localhost:8080').replace(/\/$/, '');
  return `${base}/q/s/${publicToken}`;
}

@Injectable()
export class QueueMessagingService {
  constructor(
    private repo: QueueMessagingRepository,
    private config: QueueConfigService,
  ) {}

  /**
   * Called inside the caller's transaction: writes a QUEUED outbox row only (no network).
   * Does nothing when the entry has no phone, no consent, or WhatsApp is off for the outlet.
   */
  async enqueue(
    tx: Prisma.TransactionClient,
    entry: QueueEntry,
    kind: QueueMessageKind,
    vars: Record<string, string>,
  ): Promise<void> {
    if (!entry.phoneE164 || !entry.whatsappConsent) return;
    const cfg = await this.config.get(entry.outletId);
    if (!cfg.whatsapp.enabled) return;

    const merged: Record<string, string> = {
      token: entry.token,
      name: entry.guestName,
      eta: String(entry.quotedMinutes),
      grace: String(cfg.graceMinutes),
      statusUrl: statusUrlFor(entry.publicToken),
      ...vars,
    };
    if (merged.outlet === undefined) merged.outlet = await this.repo.outletName(tx, entry.outletId);

    await this.repo.createMessage(tx, {
      tenantId: entry.tenantId,
      entryId: entry.id,
      channel: 'WHATSAPP',
      kind,
      toE164: entry.phoneE164,
      body: renderTemplate(kind, cfg.defaultLocale, merged),
      locale: cfg.defaultLocale,
    });
  }

  /**
   * Phase 6 (PLAN 2.6): same rules as `enqueue` (phone + consent + WhatsApp enabled for the outlet), for a booking.
   * The row carries `reservationId` and no `entryId`. Variables: {name} {date} {time} {party} {outlet} {deposit}
   * {statusUrl}; the caller passes date, time and deposit (reservationVars), the rest are defaulted here.
   */
  async enqueueReservation(
    tx: Prisma.TransactionClient,
    reservation: Reservation,
    kind: QueueMessageKind,
    vars: Record<string, string>,
  ): Promise<void> {
    if (!reservation.phoneE164 || !reservation.whatsappConsent) return;
    const cfg = await this.config.get(reservation.outletId);
    if (!cfg.whatsapp.enabled) return;
    const merged: Record<string, string> = {
      name: reservation.guestName,
      party: String(reservation.partySize),
      statusUrl: reservationStatusUrl(reservation.publicToken),
      ...vars,
    };
    if (merged.outlet === undefined) merged.outlet = await this.repo.outletName(tx, reservation.outletId);
    await this.repo.createMessage(tx, {
      tenantId: reservation.tenantId,
      entryId: null,
      reservationId: reservation.id,
      channel: 'WHATSAPP',
      kind,
      toE164: reservation.phoneE164,
      body: renderTemplate(kind, cfg.defaultLocale, merged),
      locale: cfg.defaultLocale,
    });
  }

  // Phase 8 H-B ---------------------------------------------------------------------------------------------
  /**
   * Staff roster message (PLAN 2.4): a QUEUED outbox row with kind STAFF_ROSTER and neither entryId nor
   * reservationId. The caller has already checked the staff member's consent and phone. Pass either the rendered
   * `body`, or `vars` ({name} {outlet} {week} {shifts}) to render the STAFF_ROSTER template. When `outletId` is
   * given, nothing is written if WhatsApp is disabled for that outlet. The sender delivers the stored body as a
   * session text (STAFF_ROSTER is not a template kind), so there is nothing to rebuild at send time.
   */
  async enqueueStaff(
    tx: Prisma.TransactionClient,
    input: { tenantId: string; toE164: string; body?: string; vars?: Record<string, string>; outletId?: string },
  ): Promise<boolean> {
    if (!input.toE164) return false;
    const cfg = input.outletId ? await this.config.get(input.outletId) : null;
    if (cfg && !cfg.whatsapp.enabled) return false;
    const locale = cfg?.defaultLocale ?? 'en';
    const body = input.body ?? renderTemplate('STAFF_ROSTER', locale, input.vars ?? {});
    await this.repo.createMessage(tx, {
      tenantId: input.tenantId,
      entryId: null,
      reservationId: null,
      channel: 'WHATSAPP',
      kind: 'STAFF_ROSTER',
      toE164: input.toE164,
      body,
      locale,
    });
    return true;
  }
  // End Phase 8 H-B
}
