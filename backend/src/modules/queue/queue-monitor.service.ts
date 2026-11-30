import { Injectable, Optional } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { DeviceAuthService } from '../auth/device-auth.service';
import { GuestConfigService } from '../guest-config/guest-config.service';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { shortName } from './queue-math';
import { QueueRepository } from './queue.repository';
import { QueueService } from './queue.service';
import { MonitorView } from './queue.types';

const WAITING_CAP = 12;
const UP_NEXT = 2;

/** GET /queue/monitor: the waiting-area TV. Short names only, no phones. */
const DEFAULT_MIN_AGE = 25;

@Injectable()
export class QueueMonitorService {
  constructor(
    private repo: QueueRepository,
    private config: QueueConfigService,
    private queue: QueueService,
    private devices: DeviceAuthService,
    @Optional() private guestConfig?: GuestConfigService,
  ) {}

  /** `deviceKey` (TV or KIOSK device) wins; otherwise the JWT user's outlet. */
  async view(deviceKey: string | undefined, auth: AuthUser | undefined, now = new Date()): Promise<MonitorView> {
    let outletId: string;
    let tenantId: string;
    if (deviceKey) {
      const device = await this.devices.authenticate(deviceKey);
      if (device.type !== 'TV' && device.type !== 'KIOSK') {
        throw apiError(401, 'DEVICE_INVALID', 'This device cannot show the queue monitor');
      }
      outletId = device.outletId;
      tenantId = device.tenantId;
    } else if (auth) {
      outletId = auth.outletId;
      tenantId = auth.tenantId;
    } else {
      throw apiError(401, 'DEVICE_INVALID', 'Device key is missing');
    }

    const outlet = await this.repo.findOutlet(outletId);
    // Same legal age the guest QR app enforces (guest ordering settings).
    const minAge = (await this.guestConfig?.get(tenantId))?.minAge ?? DEFAULT_MIN_AGE;
    const cfg = await this.config.get(outletId);
    const date = await this.queue.businessDateOf(outletId, now);
    const snap = await this.queue.snapshot(outletId, date, cfg, now);

    const calling = snap.active.filter((e) => e.status === 'CALLED').sort((a, b) => (a.calledAt?.getTime() ?? 0) - (b.calledAt?.getTime() ?? 0));
    const rest = snap.active.filter((e) => e.status !== 'CALLED');
    const pos = (id: string) => snap.flow.get(id)?.position ?? Number.MAX_SAFE_INTEGER;
    const upNext = rest
      .filter((e) => e.status === 'WAITING')
      .sort((a, b) => pos(a.id) - pos(b.id) || a.createdAt.getTime() - b.createdAt.getTime())
      .slice(0, UP_NEXT);
    const upIds = new Set(upNext.map((e) => e.id));
    const waiting = rest.filter((e) => !upIds.has(e.id)).slice(0, WAITING_CAP);

    const base = (process.env.GUEST_APP_BASE_URL ?? 'http://localhost:8080').replace(/\/$/, '');
    return {
      outletName: outlet?.name ?? '',
      now: now.toISOString(),
      languages: cfg.monitor.languages,
      nowCalling: calling.map((e) => ({ token: e.token, name: shortName(e.guestName) })),
      waiting: waiting.map((e) => ({
        token: e.token,
        name: shortName(e.guestName),
        partySize: e.partySize,
        status: e.status,
        etaMinutes: snap.flow.get(e.id)?.etaMinutes ?? null,
      })),
      upNext: upNext.map((e) => ({ token: e.token, name: shortName(e.guestName), partySize: e.partySize })),
      promo: cfg.monitor.promo,
      minAge,
      selfJoinUrl: cfg.enabled && cfg.selfJoin && outlet ? `${base}/q/${outlet.code}` : null,
    };
  }
}
