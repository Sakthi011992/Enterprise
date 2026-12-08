import { Injectable } from '@nestjs/common';
import { ChannelKind, ChannelProvider, OnlineChannel, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { RealtimeService } from '../../realtime/realtime.service';
import { outletEvent } from '../../realtime/realtime.types';
import { isAggregatorKind, OpeningHour } from '../online-math';
import { hasDriver } from '../providers/channel-provider';
import { ChannelSyncService } from '../sync/channel-sync.service';
import { OWN_ONLY_FIELDS, validateHours, validatePincodes } from './channel-rules';
import { ChannelsRepository } from './channels.repository';
import { CreateChannelDto, PauseChannelDto, UpdateChannelDto } from './dto/channels.dto';

const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal | string | number) => D(v).toFixed(2);

export interface ChannelView {
  id: string;
  outletId: string;
  kind: ChannelKind;
  provider: ChannelProvider;
  enabled: boolean;
  storeRefId: string | null;
  autoAccept: boolean;
  autoAcceptUserId: string | null;
  acceptWithinSec: number;
  prepMinutes: number;
  autoReadyOnBump: boolean;
  priceMarkupPercent: string;
  priceRounding: string;
  hours: OpeningHour[] | null;
  pausedUntil: string | null;
  paused: boolean;
  pickupEnabled: boolean;
  deliveryEnabled: boolean;
  deliveryPincodes: string[];
  deliveryFee: string;
  freeDeliveryAbove: string | null;
  minOrder: string;
  packagingCharge: string;
  deliveryMinutes: number;
  scheduleDays: number;
  lastMenuPublishAt: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface ChannelStatusView {
  id: string;
  kind: ChannelKind;
  provider: ChannelProvider;
  enabled: boolean;
  paused: boolean;
  pausedUntil: string | null;
}

/** The API shape of a channel: every config field, money as 2-dp strings. Credentials are never part of it. */
export function toChannelView(c: OnlineChannel, now = new Date()): ChannelView {
  const paused = c.pausedUntil !== null && c.pausedUntil.getTime() > now.getTime();
  return {
    id: c.id,
    outletId: c.outletId,
    kind: c.kind,
    provider: c.provider,
    enabled: c.enabled,
    storeRefId: c.storeRefId,
    autoAccept: c.autoAccept,
    autoAcceptUserId: c.autoAcceptUserId,
    acceptWithinSec: c.acceptWithinSec,
    prepMinutes: c.prepMinutes,
    autoReadyOnBump: c.autoReadyOnBump,
    priceMarkupPercent: money(c.priceMarkupPercent),
    priceRounding: c.priceRounding,
    hours: (c.hours as unknown as OpeningHour[] | null) ?? null,
    pausedUntil: c.pausedUntil ? c.pausedUntil.toISOString() : null,
    paused,
    pickupEnabled: c.pickupEnabled,
    deliveryEnabled: c.deliveryEnabled,
    deliveryPincodes: c.deliveryPincodes,
    deliveryFee: money(c.deliveryFee),
    freeDeliveryAbove: c.freeDeliveryAbove === null ? null : money(c.freeDeliveryAbove),
    minOrder: money(c.minOrder),
    packagingCharge: money(c.packagingCharge),
    deliveryMinutes: c.deliveryMinutes,
    scheduleDays: c.scheduleDays,
    lastMenuPublishAt: c.lastMenuPublishAt ? c.lastMenuPublishAt.toISOString() : null,
    createdAt: c.createdAt.toISOString(),
    updatedAt: c.updatedAt.toISOString(),
  };
}

/** Channel admin (PLAN 2.4): list, create, update, pause and resume. One channel per (outlet, kind). */
@Injectable()
export class ChannelsService {
  constructor(
    private repo: ChannelsRepository,
    private sync: ChannelSyncService,
    private audit: AuditTrailService,
    private realtime: RealtimeService,
  ) {}

  async list(auth: AuthUser): Promise<{ data: ChannelView[] }> {
    const rows = await this.repo.list(auth.outletId);
    const now = new Date();
    return { data: rows.map((c) => toChannelView(c, now)) };
  }

  /** What the POS board needs from a channel (no settings): for staff with `online.orders`. */
  async status(auth: AuthUser): Promise<{ data: ChannelStatusView[] }> {
    const rows = await this.repo.list(auth.outletId);
    const now = new Date();
    return {
      data: rows.map((c) => {
        const v = toChannelView(c, now);
        return { id: v.id, kind: v.kind, provider: v.provider, enabled: v.enabled, paused: v.paused, pausedUntil: v.pausedUntil };
      }),
    };
  }

  async create(dto: CreateChannelDto, auth: AuthUser): Promise<ChannelView> {
    this.assertProvider(dto.kind, dto.provider);
    if (await this.repo.findByKind(auth.outletId, dto.kind)) {
      throw apiError(409, 'CHANNEL_EXISTS', 'This outlet already has that channel');
    }
    const outlet = await this.repo.outletCode(auth.outletId);
    const row = await this.repo.transaction(async (tx) => {
      const created = await this.repo.create(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        kind: dto.kind,
        provider: dto.provider,
        storeRefId: isAggregatorKind(dto.kind) ? (outlet?.code ?? null) : null,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.create',
        entity: 'OnlineChannel',
        entityId: created.id,
        metadata: { kind: dto.kind, provider: dto.provider },
      });
      return created;
    });
    return toChannelView(row);
  }

  async update(id: string, dto: UpdateChannelDto, auth: AuthUser): Promise<ChannelView> {
    const channel = await this.load(id, auth);
    if (channel.kind !== 'OWN') {
      const offending = OWN_ONLY_FIELDS.find((f) => dto[f] !== undefined);
      if (offending) throw apiError(400, 'FIELD_NOT_FOR_CHANNEL', `${offending} only applies to own online ordering`, { field: offending });
    }
    if (dto.provider !== undefined) this.assertProvider(channel.kind, dto.provider);

    const data: Prisma.OnlineChannelUncheckedUpdateInput = {};
    if (dto.provider !== undefined) data.provider = dto.provider;
    if (dto.enabled !== undefined) data.enabled = dto.enabled;
    if (dto.storeRefId !== undefined) data.storeRefId = dto.storeRefId === null || dto.storeRefId.trim() === '' ? null : dto.storeRefId.trim();
    if (dto.autoAccept !== undefined) data.autoAccept = dto.autoAccept;
    if (dto.autoAcceptUserId !== undefined) data.autoAcceptUserId = dto.autoAcceptUserId;
    if (dto.acceptWithinSec !== undefined) data.acceptWithinSec = dto.acceptWithinSec;
    if (dto.prepMinutes !== undefined) data.prepMinutes = dto.prepMinutes;
    if (dto.autoReadyOnBump !== undefined) data.autoReadyOnBump = dto.autoReadyOnBump;
    if (dto.priceMarkupPercent !== undefined) data.priceMarkupPercent = D(dto.priceMarkupPercent);
    if (dto.priceRounding !== undefined) data.priceRounding = dto.priceRounding;
    if (dto.hours !== undefined) data.hours = (validateHours(dto.hours) ?? Prisma.DbNull) as unknown as Prisma.InputJsonValue;
    if (dto.pickupEnabled !== undefined) data.pickupEnabled = dto.pickupEnabled;
    if (dto.deliveryEnabled !== undefined) data.deliveryEnabled = dto.deliveryEnabled;
    if (dto.deliveryPincodes !== undefined) data.deliveryPincodes = validatePincodes(dto.deliveryPincodes);
    if (dto.deliveryFee !== undefined) data.deliveryFee = D(dto.deliveryFee);
    if (dto.freeDeliveryAbove !== undefined) data.freeDeliveryAbove = dto.freeDeliveryAbove === null ? null : D(dto.freeDeliveryAbove);
    if (dto.minOrder !== undefined) data.minOrder = D(dto.minOrder);
    if (dto.packagingCharge !== undefined) data.packagingCharge = D(dto.packagingCharge);
    if (dto.deliveryMinutes !== undefined) data.deliveryMinutes = dto.deliveryMinutes;
    if (dto.scheduleDays !== undefined) data.scheduleDays = dto.scheduleDays;

    const autoAccept = dto.autoAccept ?? channel.autoAccept;
    const autoAcceptUserId = dto.autoAcceptUserId !== undefined ? dto.autoAcceptUserId : channel.autoAcceptUserId;
    if (autoAccept && !autoAcceptUserId) {
      throw apiError(400, 'AUTO_ACCEPT_USER_REQUIRED', 'Choose the cashier recorded on auto-accepted orders');
    }
    if (dto.autoAcceptUserId && !(await this.repo.userInOutlet(auth.tenantId, dto.autoAcceptUserId, auth.outletId))) {
      throw apiError(400, 'USER_NOT_FOUND', 'The auto-accept user must be an active user of this outlet');
    }

    const row = await this.repo.transaction(async (tx) => {
      const updated = await this.repo.update(tx, id, data);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.update',
        entity: 'OnlineChannel',
        entityId: id,
        metadata: { kind: channel.kind, fields: Object.keys(data) },
      });
      return updated;
    });
    this.announce(row);
    return toChannelView(row);
  }

  /** Busy: stop taking orders for `minutes` (aggregators get a store-off job; the worker queues store-on at expiry). */
  async pause(id: string, dto: PauseChannelDto, auth: AuthUser, now = new Date()): Promise<ChannelView> {
    const channel = await this.load(id, auth);
    const until = new Date(now.getTime() + dto.minutes * 60_000);
    const row = await this.repo.transaction(async (tx) => {
      const updated = await this.repo.update(tx, id, { pausedUntil: until });
      await this.toggleStore(tx, channel, false);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.pause',
        entity: 'OnlineChannel',
        entityId: id,
        metadata: { kind: channel.kind, minutes: dto.minutes },
      });
      return updated;
    });
    this.announce(row);
    return toChannelView(row, now);
  }

  async resume(id: string, auth: AuthUser): Promise<ChannelView> {
    const channel = await this.load(id, auth);
    const wasPaused = channel.pausedUntil != null; // read before the update: the row object may be updated in place
    const row = await this.repo.transaction(async (tx) => {
      const updated = wasPaused ? await this.repo.update(tx, id, { pausedUntil: null }) : channel;
      if (wasPaused) await this.toggleStore(tx, channel, true);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.resume',
        entity: 'OnlineChannel',
        entityId: id,
        metadata: { kind: channel.kind },
      });
      return updated;
    });
    this.announce(row);
    return toChannelView(row);
  }

  private async toggleStore(tx: Prisma.TransactionClient, channel: OnlineChannel, enable: boolean): Promise<void> {
    if (!isAggregatorKind(channel.kind) || !hasDriver(channel.provider)) return;
    const storeRefId = await this.repo.outletCode(channel.outletId).then((o) => channel.storeRefId ?? o?.code ?? '');
    await this.sync.enqueue(tx, {
      channelId: channel.id,
      kind: 'STORE_TOGGLE',
      payload: { storeRefId, enable },
      tenantId: channel.tenantId,
      outletId: channel.outletId,
    });
  }

  private assertProvider(kind: ChannelKind, provider: ChannelProvider): void {
    const ok = kind === 'OWN' ? provider === 'NONE' : provider === 'URBANPIPER' || provider === 'MOCK';
    if (!ok) {
      throw apiError(400, 'PROVIDER_INVALID', kind === 'OWN' ? 'Own ordering has no provider (NONE)' : 'Swiggy and Zomato use URBANPIPER or MOCK');
    }
  }

  private async load(id: string, auth: AuthUser): Promise<OnlineChannel> {
    const channel = await this.repo.findInOutlet(id, auth.outletId);
    if (!channel) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Online channel not found');
    return channel;
  }

  private announce(c: OnlineChannel): void {
    this.realtime.publish([outletEvent(c.outletId, 'online.channel', { id: c.id, kind: c.kind, enabled: c.enabled, pausedUntil: c.pausedUntil })]);
  }
}
