import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { UpdateHrConfigDto } from './dto/hr-config.dto';
import { HrConfigRepository } from './hr-config.repository';
import { HrConfigValue, hrWithDefaults } from './hr-config.types';

const CACHE_MS = 5_000;

const invalid = (message: string, field: string) => apiError(400, 'HR_CONFIG_INVALID', message, { field });

/**
 * Per-outlet HR configuration (PLAN 2.2). `get(outletId)` is the accessor the roster, attendance and tips
 * services use; it merges the defaults when the outlet has no row.
 */
@Injectable()
export class HrConfigService {
  private cache = new Map<string, { at: number; data: HrConfigValue }>();

  constructor(private repo: HrConfigRepository) {}

  async get(outletId: string): Promise<HrConfigValue> {
    const hit = this.cache.get(outletId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;
    const row = await this.repo.find(outletId);
    const data = hrWithDefaults(row?.config);
    this.cache.set(outletId, { at: Date.now(), data });
    return data;
  }

  async update(dto: UpdateHrConfigDto, auth: Pick<AuthUser, 'tenantId' | 'outletId' | 'userId'>): Promise<HrConfigValue> {
    const next: HrConfigValue = {
      roles: dto.roles.map((r) => ({ key: r.key, name: r.name.trim(), points: r.points, minPerDay: r.minPerDay })),
      leaveTypes: dto.leaveTypes.map((t) => ({ key: t.key, name: t.name.trim(), perYear: t.perYear, paid: t.paid })),
      leaveYearStartMonth: dto.leaveYearStartMonth,
      weekStartsOn: 1,
      lateGraceMinutes: dto.lateGraceMinutes,
      absentAfterMinutes: dto.absentAfterMinutes,
      dailyOvertimeAfterHours: dto.dailyOvertimeAfterHours,
      weeklyOvertimeAfterHours: dto.weeklyOvertimeAfterHours,
      tips: {
        method: dto.tips.method,
        houseSharePercentOfService: dto.tips.houseSharePercentOfService,
        includeCashTips: dto.tips.includeCashTips,
      },
      publishViaWhatsapp: dto.publishViaWhatsapp,
    };
    const roleKeys = next.roles.map((r) => r.key);
    if (new Set(roleKeys).size !== roleKeys.length) throw invalid('Role keys must be unique', 'roles');
    if (next.roles.some((r) => r.name.length === 0)) throw invalid('Role names cannot be blank', 'roles');
    const typeKeys = next.leaveTypes.map((t) => t.key);
    if (new Set(typeKeys).size !== typeKeys.length) throw invalid('Leave type keys must be unique', 'leaveTypes');
    if (next.leaveTypes.some((t) => t.name.length === 0)) throw invalid('Leave type names cannot be blank', 'leaveTypes');
    if (next.absentAfterMinutes < next.lateGraceMinutes) {
      throw invalid('Absent after must be at least the late grace', 'absentAfterMinutes');
    }
    await this.repo.upsert(auth.tenantId, auth.outletId, next as any, auth.userId ?? null);
    this.cache.delete(auth.outletId);
    return next;
  }
}
