import { Injectable } from '@nestjs/common';
import { Shift } from '@prisma/client';
import { HrSupportRepository } from '../hr-support.repository';
import { StaffRepository } from '../staff/staff.repository';
import { StaffService } from '../staff/staff.service';
import { toShiftView } from './roster-math';
import { ShiftView } from './roster.types';

/** Turns shift rows into `ShiftView`s (names, station, template, outlet-local times). Shared by every H-B service. */
@Injectable()
export class ShiftViewService {
  constructor(
    private staff: StaffService,
    private staffRepo: StaffRepository,
    private support: HrSupportRepository,
  ) {}

  async timezone(outletId: string): Promise<string> {
    return (await this.support.findOutlet(outletId))?.timezone ?? 'Asia/Kolkata';
  }

  async views(shifts: Shift[], outletId: string, tz?: string): Promise<ShiftView[]> {
    if (!shifts.length) return [];
    const zone = tz ?? (await this.timezone(outletId));
    const [records, stations, templates] = await Promise.all([
      this.staff.profilesByIds([...new Set(shifts.map((s) => s.staffId))]),
      this.staffRepo.stationsByIds([...new Set(shifts.map((s) => s.stationId).filter((x): x is string => !!x))]),
      this.staffRepo.templatesByIds([...new Set(shifts.map((s) => s.templateId).filter((x): x is string => !!x))]),
    ]);
    const ctx = {
      tz: zone,
      staff: new Map(records.map((r) => [r.id, r] as const)),
      stations: new Map(stations.map((s) => [s.id, s] as const)),
      templates: new Map(templates.map((t) => [t.id, t] as const)),
    };
    return shifts.map((s) => toShiftView(s, ctx));
  }

  async view(shift: Shift, outletId: string): Promise<ShiftView> {
    return (await this.views([shift], outletId))[0];
  }
}
