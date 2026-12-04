import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { toDateOnly } from '../../../common/pricing/business-date';
import { maskPhone } from '../../queue-messaging/queue-templates';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { canEdit, isoOf, nameOf, num } from '../hr-common';
import { HrSupportRepository } from '../hr-support.repository';
import { CreateStaffDto, UpdateStaffDto } from './staff.dto';
import { StaffRepository } from './staff.repository';
import { StaffRecord, StaffView } from './staff.types';

export function toStaffView(r: StaffRecord, withCost: boolean): StaffView {
  return {
    id: r.id,
    userId: r.userId,
    name: r.name,
    username: r.username,
    phone: r.phone ? maskPhone(r.phone) : null,
    roleKey: r.roleKey,
    designation: r.designation,
    defaultStationId: r.defaultStationId,
    ...(withCost ? { hourlyCost: r.hourlyCost === null ? null : num(r.hourlyCost) } : {}),
    maxWeeklyHours: r.maxWeeklyHours,
    joinedOn: r.joinedOn ? isoOf(r.joinedOn) : null,
    whatsappConsent: r.whatsappConsent,
    active: r.active,
  };
}

/**
 * Staff profiles (PLAN 2.4): one per user and outlet. H-C reads them through `profileForUser` and
 * `profilesByOutlet`.
 */
@Injectable()
export class StaffService {
  constructor(
    private repo: StaffRepository,
    private support: HrSupportRepository,
    private config: HrConfigService,
  ) {}

  // ---- lookups for other modules (H-C) ---------------------------------------------------------------------

  /** The user's profile at the outlet (active or not), or null. */
  async profileForUser(userId: string, outletId: string): Promise<StaffRecord | null> {
    const p = await this.repo.findProfileByUser(userId, outletId);
    return p ? (await this.withUsers([p]))[0] : null;
  }

  /** The outlet's profiles with names and phones; active ones only unless `includeInactive`. */
  async profilesByOutlet(outletId: string, opts: { includeInactive?: boolean } = {}): Promise<StaffRecord[]> {
    return this.withUsers(await this.repo.profilesByOutlet(outletId, !!opts.includeInactive));
  }

  /** Profiles by id (any outlet of the tenant), with names. */
  async profilesByIds(ids: string[]): Promise<StaffRecord[]> {
    return this.withUsers(await this.repo.profilesByIds(ids));
  }

  async withUsers<P extends { userId: string }>(profiles: P[]): Promise<(P & { name: string; username: string; phone: string | null })[]> {
    const users = await this.support.users([...new Set(profiles.map((p) => p.userId))]);
    const byId = new Map(users.map((u) => [u.id, u] as const));
    return profiles.map((p) => {
      const u = byId.get(p.userId);
      return { ...p, name: nameOf(u), username: u?.username ?? '', phone: u?.phone ?? null };
    });
  }

  // ---- API -------------------------------------------------------------------------------------------------

  /** GET /hr/staff */
  async list(auth: AuthUser): Promise<{ data: StaffView[] }> {
    const withCost = canEdit(auth, 'hr.roster');
    const records = await this.profilesByOutlet(auth.outletId, { includeInactive: true });
    return { data: records.map((r) => toStaffView(r, withCost)) };
  }

  /** POST /hr/staff */
  async create(dto: CreateStaffDto, auth: AuthUser): Promise<StaffView> {
    const [user] = await this.support.users([dto.userId]);
    if (!user || user.deletedAt) throw apiError(404, 'USER_NOT_FOUND', 'User not found');
    if (!user.isActive) throw apiError(400, 'USER_INACTIVE', 'This user is deactivated');
    if (!(await this.support.userInOutlet(dto.userId, auth.outletId))) {
      throw apiError(400, 'USER_NOT_IN_OUTLET', 'This user does not have access to this outlet');
    }
    await this.checkRole(dto.roleKey, auth.outletId);
    if (dto.defaultStationId) await this.checkStation(dto.defaultStationId, auth.outletId);
    if (await this.repo.findProfileByUser(dto.userId, auth.outletId)) {
      throw apiError(409, 'STAFF_EXISTS', 'This user already has a staff profile at this outlet');
    }
    const row = await this.repo.createProfile({
      tenantId: auth.tenantId,
      outletId: auth.outletId,
      userId: dto.userId,
      roleKey: dto.roleKey,
      designation: clean(dto.designation),
      defaultStationId: dto.defaultStationId ?? null,
      hourlyCost: dto.hourlyCost === undefined || dto.hourlyCost === null ? null : new Prisma.Decimal(dto.hourlyCost),
      maxWeeklyHours: dto.maxWeeklyHours ?? 48,
      joinedOn: dto.joinedOn ? toDateOnly(dto.joinedOn.slice(0, 10)) : null,
      whatsappConsent: dto.whatsappConsent ?? false,
      active: dto.active ?? true,
    });
    return toStaffView((await this.withUsers([row]))[0], canEdit(auth, 'hr.roster'));
  }

  /** PATCH /hr/staff/:id */
  async update(id: string, dto: UpdateStaffDto, auth: AuthUser): Promise<StaffView> {
    const current = await this.repo.findProfile(id, auth.outletId);
    if (!current) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff profile not found');
    if (dto.roleKey !== undefined) await this.checkRole(dto.roleKey, auth.outletId);
    if (dto.defaultStationId) await this.checkStation(dto.defaultStationId, auth.outletId);
    const data: Prisma.StaffProfileUncheckedUpdateInput = {};
    if (dto.roleKey !== undefined) data.roleKey = dto.roleKey;
    if (dto.designation !== undefined) data.designation = clean(dto.designation);
    if (dto.defaultStationId !== undefined) data.defaultStationId = dto.defaultStationId;
    if (dto.hourlyCost !== undefined) data.hourlyCost = dto.hourlyCost === null ? null : new Prisma.Decimal(dto.hourlyCost);
    if (dto.maxWeeklyHours !== undefined) data.maxWeeklyHours = dto.maxWeeklyHours;
    if (dto.joinedOn !== undefined) data.joinedOn = dto.joinedOn ? toDateOnly(dto.joinedOn.slice(0, 10)) : null;
    if (dto.whatsappConsent !== undefined) data.whatsappConsent = dto.whatsappConsent;
    if (dto.active !== undefined) data.active = dto.active;
    const row = Object.keys(data).length ? await this.repo.updateProfile(id, data) : current;
    return toStaffView((await this.withUsers([row]))[0], canEdit(auth, 'hr.roster'));
  }

  private async checkRole(roleKey: string, outletId: string): Promise<void> {
    const cfg = await this.config.get(outletId);
    if (!cfg.roles.some((r) => r.key === roleKey)) throw apiError(400, 'ROLE_INVALID', `Unknown role "${roleKey}"`, { field: 'roleKey' });
  }

  private async checkStation(stationId: string, outletId: string): Promise<void> {
    const s = await this.repo.findStation(stationId, outletId);
    if (!s || !s.active) throw apiError(400, 'STATION_INVALID', 'Unknown or inactive station', { field: 'defaultStationId' });
  }
}

const clean = (v: string | null | undefined): string | null => {
  const t = v?.trim();
  return t ? t : null;
};
