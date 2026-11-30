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
}
