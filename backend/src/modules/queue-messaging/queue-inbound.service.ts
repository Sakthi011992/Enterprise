import { forwardRef, Inject, Injectable, Logger } from '@nestjs/common';
import { QueueEntry, QueueMessageKind } from '@prisma/client';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { hashToken } from '../auth/token.util';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { normalisePhone, parseReply, ReplyKeyword } from '../queue/queue-math';
import { QueueService } from '../queue/queue.service';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent } from '../realtime/realtime.types';
import { QueueMessagingRepository } from './queue-messaging.repository';
import { QueueMessagingService } from './queue-messaging.service';
import { maskPhone, renderTemplate } from './queue-templates';

export interface InboundResult {
  handled: ReplyKeyword;
  entryId: string | null;
}

/** Guest replies (STATUS, CANCEL, 5 MIN) arriving from the WhatsApp webhook or the dev endpoint. */
@Injectable()
export class QueueInboundService {
  private readonly logger = new Logger(QueueInboundService.name);

  constructor(
    private repo: QueueMessagingRepository,
    private messaging: QueueMessagingService,
    private config: QueueConfigService,
    private realtime: RealtimeService,
    @Inject(forwardRef(() => QueueService)) private queue: QueueService,
  ) {}

  /** Normalises a raw phone ("98765 43210", "919876543210", "+91...") to E.164 or null. */
  normalise(phone: string): string | null {
    return normalisePhone(phone);
  }

  async handle(phone: string, text: string, now = new Date()): Promise<InboundResult> {
    const e164 = normalisePhone(phone);
    if (!e164) {
      this.logger.warn(`Inbound message from an unparseable number (${maskPhone(phone)}) ignored`);
      return { handled: 'UNKNOWN', entryId: null };
    }
    const keyword = parseReply(text);
    const found = await TenantContext.runAsSystem(() => this.locate(e164, now));
    if (!found) {
      this.logger.log(`Inbound from ${maskPhone(e164)} (${keyword}): no tenant could be resolved, no reply sent`);
      return { handled: keyword, entryId: null };
    }

    return TenantContext.run({ tenantId: found.tenantId, outletId: found.outletId ?? undefined }, async () => {
      const entry = found.entry;
      const active = !!found.active && !!entry;
      await this.repo.createInbound({
        tenantId: found.tenantId,
        entryId: entry?.id ?? null,
        body: (text ?? '').slice(0, 500),
        locale: 'en',
      });

      if (!active || !entry) {
        // Unknown number, or an entry that is already closed: nothing to change, just help.
        await this.reply(found, e164, entry, 'HELP', {});
        return { handled: keyword, entryId: entry?.id ?? null };
      }

      await this.react(entry, e164, keyword, now);
      await this.repo.setLastReply(entry.id, (text ?? '').trim().replace(/\s+/g, ' ').toUpperCase().slice(0, 40));
      this.realtime.publish([outletEvent(entry.outletId, 'queue.reply', { entryId: entry.id, keyword })]);
      return { handled: keyword, entryId: entry.id };
    });
  }

  private async react(entry: QueueEntry, e164: string, keyword: ReplyKeyword, now: Date): Promise<void> {
    const found: Ctx = { tenantId: entry.tenantId, outletId: entry.outletId };
    switch (keyword) {
      case 'STATUS': {
        const s = await this.queue.statusOf(entry.id);
        const position = s?.position ?? null;
        const eta = s?.etaMinutes ?? null;
        await this.reply(found, e164, entry, 'STATUS', {
          position: position != null ? String(position) : '-',
          eta: eta != null ? String(eta) : String(entry.quotedMinutes),
        });
        return;
      }
      case 'CANCEL': {
        await this.queue.cancelBySystem(entry.id);
        // cancelBySystem may already have queued the CANCELLED message; never send it twice.
        const sent = await this.repo.hasOutMessageSince(entry.id, 'CANCELLED', new Date(now.getTime() - 1000));
        if (!sent) await this.reply(found, e164, entry, 'CANCELLED', {});
        return;
      }
      case 'LATE': {
        let extended = false;
        if (entry.status === 'CALLED' && !entry.graceExtended) {
          extended = (await this.queue.extendGrace(entry.id)).extended;
        }
        await this.reply(found, e164, entry, extended ? 'GRACE_EXTENDED' : 'GRACE_REFUSED', {});
        return;
      }
      default:
        await this.reply(found, e164, entry, 'HELP', {});
    }
  }

  /** Enqueues a reply for a known entry; for a number without an entry writes the HELP row directly. */
  private async reply(
    found: Ctx,
    e164: string,
    entry: QueueEntry | null,
    kind: QueueMessageKind,
    vars: Record<string, string>,
  ): Promise<void> {
    if (entry) {
      await this.repo.transaction((tx) => this.messaging.enqueue(tx, entry, kind, vars));
      return;
    }
    // No entry to hang the reply on: HELP only, locale from the outlet config when we know the outlet.
    const locale = found.outletId ? (await this.config.get(found.outletId)).defaultLocale : 'en';
    await this.repo.createMessage(undefined, {
      tenantId: found.tenantId,
      entryId: null,
      channel: 'WHATSAPP',
      kind: 'HELP',
      toE164: e164,
      body: renderTemplate('HELP', locale, {}),
      locale,
    });
  }

  /** Active entry today, else the latest entry of any status (for its tenant), else the sole tenant. */
  private async locate(e164: string, now: Date): Promise<Located | null> {
    const hash = hashToken(e164);
    const tzs = new Map<string, string>();
    for (const e of await this.repo.findActiveByPhoneHash(hash)) {
      let tz = tzs.get(e.outletId);
      if (!tz) {
        tz = await this.repo.outletTimezone(e.outletId);
        tzs.set(e.outletId, tz);
      }
      if (e.businessDate.getTime() === toDateOnly(businessDateFor(now, tz, '05:00')).getTime()) {
        return { tenantId: e.tenantId, outletId: e.outletId, entry: e, active: true, e164 };
      }
    }
    const last = await this.repo.findLatestByPhoneHash(hash);
    if (last) return { tenantId: last.tenantId, outletId: last.outletId, entry: last, active: false, e164 };
    const tenantId = await this.repo.soleTenantId();
    return tenantId ? { tenantId, outletId: null, entry: null, active: false, e164 } : null;
  }
}

interface Ctx {
  tenantId: string;
  outletId: string | null;
}

interface Located {
  tenantId: string;
  outletId: string | null;
  entry: QueueEntry | null;
  active?: boolean;
  e164: string;
}
