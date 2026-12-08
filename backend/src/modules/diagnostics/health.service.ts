import { Injectable } from '@nestjs/common';
import { redact } from '../../common/logging/redact';
import { DiagnosticsRepository, POS_TYPES, SCREEN_TYPES } from './diagnostics.repository';
import { HOUR_MS, MINUTE_MS } from './diagnostics.types';

export type TileStatus = 'OK' | 'WARN' | 'DOWN';
export type HealthTile = { key: string; status: TileStatus; text: string };
export type IssueAction = 'RESTART_DEVICE' | 'RETRY';

export const DEVICE_STALE_MS = 10 * MINUTE_MS;
export const BACKLOG_MS = 5 * MINUTE_MS;
const ISSUE_WINDOW_MS = 24 * HOUR_MS;

const worst = (a: TileStatus, b: TileStatus): TileStatus => (a === 'DOWN' || b === 'DOWN' ? 'DOWN' : a === 'WARN' || b === 'WARN' ? 'WARN' : 'OK');

/** System health tiles, recent issues and checks for the tenant Monitoring screen (and ticket snapshots). */
@Injectable()
export class HealthService {
  now: () => Date = () => new Date();

  constructor(private repo: DiagnosticsRepository) {}

  async health(tenantId: string, outletId?: string) {
    const now = this.now();
    const hourAgo = new Date(now.getTime() - HOUR_MS);
    const devices = await this.repo.listDevices(tenantId, outletId);
    const online = (d: { lastSeenAt: Date | null }) => !!d.lastSeenAt && now.getTime() - d.lastSeenAt.getTime() <= DEVICE_STALE_MS;
    const tiles: HealthTile[] = [];

    const pos = devices.filter((d) => POS_TYPES.includes(d.type));
    tiles.push(this.deviceTile('pos_sync', pos, online, 'POS devices'));

    const [failedPrints, offlinePrinters] = await Promise.all([
      this.repo.countFailedPrintJobs(tenantId, hourAgo, outletId),
      this.repo.countOfflinePrinters(tenantId, outletId),
    ]);
    tiles.push({
      key: 'printers',
      status: failedPrints >= 5 || offlinePrinters > 0 ? 'DOWN' : failedPrints > 0 ? 'WARN' : 'OK',
      text: failedPrints || offlinePrinters ? `${failedPrints} failed print job(s) in the last hour, ${offlinePrinters} printer(s) offline` : 'All printers reachable',
    });

    const failedPayments = await this.repo.sumEvents(tenantId, 'PAYMENT', 'ERROR', hourAgo, outletId);
    tiles.push({
      key: 'payments',
      status: failedPayments >= 5 ? 'DOWN' : failedPayments > 0 ? 'WARN' : 'OK',
      text: failedPayments ? `${failedPayments} failed payment(s) in the last hour` : 'No failed payments',
    });

    const failedWa = await this.repo.countFailedWhatsapp(tenantId, hourAgo);
    tiles.push({
      key: 'whatsapp',
      status: failedWa >= 5 ? 'DOWN' : failedWa > 0 ? 'WARN' : 'OK',
      text: failedWa ? `${failedWa} WhatsApp message(s) failed in the last hour` : 'WhatsApp messages sending normally',
    });

    const screens = devices.filter((d) => SCREEN_TYPES.includes(d.type));
    tiles.push(this.deviceTile('screens', screens, online, 'Screens'));

    const offlineQueue = await this.repo.sumEventsByCode(tenantId, 'OFFLINE_QUEUE', new Date(now.getTime() - 30 * MINUTE_MS));
    tiles.push({
      key: 'offline_queue',
      status: offlineQueue > 0 ? 'WARN' : 'OK',
      text: offlineQueue ? 'A device is holding changes it could not send' : 'No device is holding unsent changes',
    });

    const channels = await this.repo.countChannels(tenantId, outletId);
    if (channels === 0) {
      tiles.push({ key: 'online_channels', status: 'OK', text: 'No online channels connected' });
    } else {
      const [stale, failed] = await Promise.all([
        this.repo.countStaleSyncJobs(tenantId, new Date(now.getTime() - BACKLOG_MS), outletId),
        this.repo.countFailedSyncJobs(tenantId, hourAgo, outletId),
      ]);
      tiles.push({
        key: 'online_channels',
        status: stale > 0 ? 'DOWN' : failed > 0 ? 'WARN' : 'OK',
        text: stale || failed ? `${stale} update(s) waiting, ${failed} failed in the last hour` : 'Online channels in sync',
      });
    }

    const overall = tiles.reduce<TileStatus>((acc, t) => worst(acc, t.status), 'OK');
    return { overall, tiles, appVersion: this.mainVersion(devices) };
  }

  private deviceTile(key: string, list: { lastSeenAt: Date | null }[], online: (d: { lastSeenAt: Date | null }) => boolean, label: string): HealthTile {
    if (list.length === 0) return { key, status: 'OK', text: `No ${label.toLowerCase()} registered` };
    const up = list.filter(online).length;
    if (up === list.length) return { key, status: 'OK', text: `${up} of ${list.length} ${label.toLowerCase()} online` };
    return { key, status: up === 0 ? 'DOWN' : 'WARN', text: `${up} of ${list.length} ${label.toLowerCase()} online` };
  }

  /** The most common app version among devices (ties: the higher string). */
  private mainVersion(devices: { appVersion: string | null }[]): string | null {
    const count = new Map<string, number>();
    for (const d of devices) if (d.appVersion) count.set(d.appVersion, (count.get(d.appVersion) ?? 0) + 1);
    let best: string | null = null;
    for (const [v, n] of count) if (best === null || n > count.get(best)! || (n === count.get(best)! && v > best)) best = v;
    return best;
  }

  /** Recent warnings and errors grouped by fingerprint, newest first. */
  async issues(tenantId: string, q: { outletId?: string; deviceId?: string }) {
    const now = this.now();
    const rows = await this.repo.listEvents(tenantId, {
      since: new Date(now.getTime() - ISSUE_WINDOW_MS),
      minSeverity: 'WARN',
      deviceId: q.deviceId,
      outletId: q.outletId,
      take: 300,
    });
    const groups = new Map<string, { head: (typeof rows)[number]; count: number }>();
    for (const r of rows) {
      const key = r.fingerprint ?? r.id;
      const g = groups.get(key);
      if (g) g.count += r.count;
      else groups.set(key, { head: r, count: r.count });
    }
    const deviceIds = [...new Set([...groups.values()].map((g) => g.head.deviceId).filter((x): x is string => !!x))];
    const names = deviceIds.length ? await this.repo.deviceNames(tenantId, deviceIds) : [];
    const nameOf = new Map(names.map((n) => [n.id, n.name]));
    const data = [...groups.values()].map(({ head, count }) => ({
      id: head.id,
      time: head.lastSeenAt,
      device: head.deviceId ? (nameOf.get(head.deviceId) ?? null) : null,
      issue: head.message,
      count,
      status: head.status,
      actions: this.actionsFor(head),
    }));
    return { data };
  }

  private actionsFor(e: { source: string; deviceId: string | null }): IssueAction[] {
    const out: IssueAction[] = [];
    if (e.source === 'PRINT' || e.source === 'WHATSAPP' || e.source === 'CHANNEL') out.push('RETRY');
    if (e.deviceId && (e.source === 'CLIENT' || e.source === 'DEVICE')) out.push('RESTART_DEVICE');
    return out;
  }

  /** Latest run per check with the last 24 h of results. */
  async checks(tenantId: string) {
    const now = this.now();
    const rows = await this.repo.recentChecks(tenantId, new Date(now.getTime() - ISSUE_WINDOW_MS)); // newest first
    const byCheck = new Map<string, typeof rows>();
    for (const r of rows) {
      const list = byCheck.get(r.check) ?? [];
      list.push(r);
      byCheck.set(r.check, list);
    }
    const data = [...byCheck.entries()].map(([check, list]) => ({
      check,
      ok: list[0].ok,
      detail: list[0].detail,
      durationMs: list[0].durationMs,
      at: list[0].createdAt,
      history: list.map((r) => ({ ok: r.ok, at: r.createdAt })),
    }));
    return { data: data.sort((a, b) => a.check.localeCompare(b.check)) };
  }

  /** Masked events of the last hour, health and versions: what a ticket carries. */
  async snapshot(tenantId: string, outletId?: string) {
    const now = this.now();
    const [events, health, devices] = await Promise.all([
      this.repo.listEvents(tenantId, { since: new Date(now.getTime() - HOUR_MS), outletId, take: 100 }),
      this.health(tenantId, outletId),
      this.repo.listDevices(tenantId, outletId),
    ]);
    return {
      takenAt: now.toISOString(),
      events: events.map((e) => ({
        at: e.lastSeenAt,
        source: e.source,
        severity: e.severity,
        code: e.code,
        message: redact(e.message),
        count: e.count,
        deviceId: e.deviceId,
        appVersion: e.appVersion,
      })),
      health: { overall: health.overall, tiles: health.tiles },
      versions: devices.map((d) => ({ deviceId: d.id, name: d.name, appVersion: d.appVersion, mode: d.mode })),
    };
  }
}
