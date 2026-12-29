import { forwardRef, HttpException, Inject, Injectable, Logger, OnModuleDestroy, OnModuleInit, Optional } from '@nestjs/common';
import { QueueEntry, QueueMessage, Reservation } from '@prisma/client';
import { metrics } from '../../common/logging/metrics';
import { DiagnosticsService } from '../diagnostics/diagnostics.service';
import { WorkerHeartbeats } from '../diagnostics/worker-heartbeats';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { LimitService } from '../entitlements/limit.service';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { QueueService } from '../queue/queue.service';
import { reservationVars } from '../reservations/reservation-vars';
import { QueueMessagingRepository } from './queue-messaging.repository';
import { statusUrlFor } from './queue-messaging.service';
import { MessageProvider, PermanentSendError, QUEUE_SMS_PROVIDER, QUEUE_WHATSAPP_PROVIDER } from './providers/message-provider';

export const SENDER_INTERVAL_MS = 5_000;
export const SENDER_BATCH = 20;
/** A claimed row with no providerId after this long is treated as lost and queued again. */
export const STUCK_AFTER_MS = 2 * 60_000;
export const MAX_ATTEMPTS = 3;
/** Wait before the next try, indexed by failures so far minus one. Three failures end in FAILED. */
export const BACKOFF_MS = [30_000, 2 * 60_000, 10 * 60_000];

/** Drains the `queue_messages` outbox (PLAN 2.5): claim, send, back off, fall back to SMS. */
@Injectable()
export class QueueSenderService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(QueueSenderService.name);
  private timer?: NodeJS.Timeout;
  private running = false;

  constructor(
    private repo: QueueMessagingRepository,
    private config: QueueConfigService,
    @Inject(QUEUE_WHATSAPP_PROVIDER) private whatsapp: MessageProvider,
    @Inject(QUEUE_SMS_PROVIDER) private sms: MessageProvider,
    @Inject(forwardRef(() => QueueService)) private queue: QueueService,
    @Optional() private limits?: LimitService, // Phase 11 S-C: monthly WhatsApp meter
    @Optional() private diagnostics?: DiagnosticsService, // Phase 11 S-D
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      WorkerHeartbeats.beat('queue-sender');
      this.runOnce().catch((e) => this.logger.warn(`Queue sender failed: ${(e as Error).message}`));
    }, SENDER_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  /** One pass. Returns how many rows this process claimed. */
  async runOnce(now = new Date()): Promise<number> {
    if (this.running) return 0;
    this.running = true;
    try {
      return await TenantContext.runAsSystem(async () => {
        const stuck = await this.repo.releaseStuck(new Date(now.getTime() - STUCK_AFTER_MS));
        if (stuck > 0) this.logger.warn(`${stuck} queue message(s) were claimed but never sent; queued again`);
        const rows = await this.repo.dueQueued(now, SENDER_BATCH);
        let claimed = 0;
        for (const row of rows) {
          if (await this.process(row, now)) claimed++;
        }
        return claimed;
      });
    } finally {
      this.running = false;
    }
  }

  private async process(row: QueueMessage, now: Date): Promise<boolean> {
    if (!(await this.repo.claim(row.id))) return false; // another worker has it
    const attempts = row.attempts + 1;
    let metered = false;
    try {
      if (!row.toE164 || !row.kind) throw new NonRetryable('No recipient (phone cleared or missing)');
      if (row.channel !== 'SMS') metered = await this.meterWhatsapp(row.tenantId); // Phase 11 S-C
      const entry = row.entryId ? await this.repo.findEntry(row.entryId) : null;
      const reservation = !entry && row.reservationId ? await this.repo.findReservation(row.reservationId) : null;
      const vars = entry ? await this.varsFor(row, entry) : reservation ? await this.reservationVarsFor(reservation) : storedVars(row.vars);
      const provider = row.channel === 'SMS' ? this.sms : this.whatsapp;
      const { providerId } = await provider.send(row.toE164, row.body, { kind: row.kind, locale: row.locale, vars });
      await this.repo.markSent(row.id, providerId);
      if (row.channel === 'WHATSAPP') metrics.inc('whatsapp_sent_total');
    } catch (e) {
      if (metered) await this.limits?.refund(row.tenantId, 'whatsapp_messages', 1).catch(() => undefined);
      const msg = ((e as Error).message ?? 'send failed').slice(0, 300);
      if (e instanceof NonRetryable || e instanceof PermanentSendError || attempts >= MAX_ATTEMPTS) {
        await this.repo.markFailed(row.id, msg);
        this.logger.warn(`Queue message ${row.id} failed for good after ${attempts} attempt(s): ${msg}`);
        if (row.channel === 'WHATSAPP') void this.diagnostics?.record({ tenantId: row.tenantId, source: 'WHATSAPP', severity: 'ERROR', code: 'WHATSAPP_SEND_FAILED', message: `WhatsApp message failed after ${attempts} attempt(s): ${msg}` });
        await this.smsFallback(row);
      } else {
        const wait = BACKOFF_MS[Math.min(attempts - 1, BACKOFF_MS.length - 1)];
        await this.repo.markRetry(row.id, new Date(now.getTime() + wait), msg);
        this.logger.warn(`Queue message ${row.id} attempt ${attempts} failed, retrying in ${wait / 1000}s: ${msg}`);
      }
    }
    return true;
  }

  /** Counts one WhatsApp message against the plan. Over the limit it fails for good (LIMIT_REACHED). */
  private async meterWhatsapp(tenantId: string): Promise<boolean> {
    if (!this.limits) return false;
    try {
      await this.limits.meter(tenantId, 'whatsapp_messages', 1);
      return true;
    } catch (e) {
      if (e instanceof HttpException) throw new NonRetryable('LIMIT_REACHED: monthly WhatsApp message limit reached');
      throw e;
    }
  }

  /** Template variables are rebuilt at send time so position and ETA are current. */
  private async varsFor(row: QueueMessage, entry: QueueEntry): Promise<Record<string, string>> {
    const cfg = await this.config.get(entry.outletId);
    const vars: Record<string, string> = {
      name: entry.guestName,
      token: entry.token,
      outlet: await this.repo.outletName(undefined, entry.outletId),
      grace: String(cfg.graceMinutes),
      eta: String(entry.quotedMinutes),
      position: '-',
      statusUrl: statusUrlFor(entry.publicToken),
    };
    if (row.kind === 'TOKEN_CREATED') {
      try {
        const s = await TenantContext.run({ tenantId: entry.tenantId, outletId: entry.outletId }, () =>
          this.queue.statusOf(entry.id),
        );
        if (s?.position != null) vars.position = String(s.position);
        if (s?.etaMinutes != null) vars.eta = String(s.etaMinutes);
      } catch (e) {
        this.logger.debug(`statusOf failed for ${entry.id}, using quoted values: ${(e as Error).message}`);
      }
    }
    return vars;
  }

  /** Phase 6: booking variables are rebuilt from the booking row at send time (time or party may have changed). */
  private async reservationVarsFor(r: Reservation): Promise<Record<string, string>> {
    const [name, tz] = await Promise.all([this.repo.outletName(undefined, r.outletId), this.repo.outletTimezone(r.outletId)]);
    return reservationVars(r, name, tz);
  }

  private async smsFallback(row: QueueMessage): Promise<void> {
    if (row.channel !== 'WHATSAPP' || !row.toE164 || !row.kind || (!row.entryId && !row.reservationId)) return;
    try {
      let outletId: string | null = null;
      if (row.entryId) outletId = (await this.repo.findEntry(row.entryId))?.outletId ?? null;
      else if (row.reservationId) outletId = (await this.repo.findReservation(row.reservationId))?.outletId ?? null;
      if (!outletId) return;
      const cfg = await this.config.get(outletId);
      if (!cfg.smsFallback.enabled) return;
      await this.repo.createMessage(undefined, {
        tenantId: row.tenantId,
        entryId: row.entryId,
        reservationId: row.reservationId,
        channel: 'SMS',
        kind: row.kind,
        toE164: row.toE164,
        body: row.body,
        locale: row.locale,
      });
    } catch (e) {
      this.logger.warn(`SMS fallback for ${row.id} failed: ${(e as Error).message}`);
    }
  }
}

class NonRetryable extends Error {}

/** Variables saved with the message (bills, online orders). Anything that is not a plain text map is ignored. */
function storedVars(json: unknown): Record<string, string> {
  if (!json || typeof json !== 'object' || Array.isArray(json)) return {};
  return Object.fromEntries(Object.entries(json).filter((e): e is [string, string] => typeof e[1] === 'string'));
}
