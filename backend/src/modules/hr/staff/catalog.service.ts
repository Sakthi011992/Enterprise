import { Injectable } from '@nestjs/common';
import { Prisma, ShiftTemplate, Station } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { parseHHMM } from '../../../common/pricing/business-date';
import { CreateStationDto, CreateTemplateDto, UpdateStationDto, UpdateTemplateDto } from './staff.dto';
import { StaffRepository } from './staff.repository';
import { StationView, TemplateView } from './staff.types';

export const toStationView = (s: Pick<Station, 'id' | 'name' | 'active'>): StationView => ({ id: s.id, name: s.name, active: s.active });

export const toTemplateView = (t: ShiftTemplate): TemplateView => ({
  id: t.id,
  name: t.name,
  startTime: t.startTime,
  endTime: t.endTime,
  overnight: parseHHMM(t.endTime) <= parseHHMM(t.startTime),
  breakMinutes: t.breakMinutes,
  color: t.color,
  active: t.active,
});

/** Stations and shift templates (no hard delete: `active: false`). */
@Injectable()
export class CatalogService {
  constructor(private repo: StaffRepository) {}

  async listStations(auth: AuthUser): Promise<{ data: StationView[] }> {
    return { data: (await this.repo.listStations(auth.outletId)).map(toStationView) };
  }

  async createStation(dto: CreateStationDto, auth: AuthUser): Promise<StationView> {
    const name = dto.name.trim();
    if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter a name');
    if (await this.repo.findStationByName(auth.outletId, name)) throw apiError(409, 'STATION_EXISTS', 'A station with this name exists');
    return toStationView(await this.repo.createStation({ tenantId: auth.tenantId, outletId: auth.outletId, name }));
  }

  async updateStation(id: string, dto: UpdateStationDto, auth: AuthUser): Promise<StationView> {
    const current = await this.repo.findStation(id, auth.outletId);
    if (!current) throw apiError(404, 'STATION_NOT_FOUND', 'Station not found');
    const data: { name?: string; active?: boolean } = {};
    if (dto.name !== undefined) {
      const name = dto.name.trim();
      if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter a name');
      const clash = await this.repo.findStationByName(auth.outletId, name);
      if (clash && clash.id !== id) throw apiError(409, 'STATION_EXISTS', 'A station with this name exists');
      data.name = name;
    }
    if (dto.active !== undefined) data.active = dto.active;
    return toStationView(Object.keys(data).length ? await this.repo.updateStation(id, data) : current);
  }

  async listTemplates(auth: AuthUser): Promise<{ data: TemplateView[] }> {
    return { data: (await this.repo.listTemplates(auth.outletId)).map(toTemplateView) };
  }

  async createTemplate(dto: CreateTemplateDto, auth: AuthUser): Promise<TemplateView> {
    const name = dto.name.trim();
    if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter a name');
    this.checkTimes(dto.startTime, dto.endTime);
    if (await this.repo.findTemplateByName(auth.outletId, name)) throw apiError(409, 'TEMPLATE_EXISTS', 'A template with this name exists');
    const row = await this.repo.createTemplate({
      tenantId: auth.tenantId,
      outletId: auth.outletId,
      name,
      startTime: dto.startTime,
      endTime: dto.endTime,
      breakMinutes: dto.breakMinutes ?? 30,
      color: dto.color?.trim() || null,
    });
    return toTemplateView(row);
  }

  async updateTemplate(id: string, dto: UpdateTemplateDto, auth: AuthUser): Promise<TemplateView> {
    const current = await this.repo.findTemplate(id, auth.outletId);
    if (!current) throw apiError(404, 'TEMPLATE_NOT_FOUND', 'Shift template not found');
    this.checkTimes(dto.startTime ?? current.startTime, dto.endTime ?? current.endTime);
    const data: Prisma.ShiftTemplateUncheckedUpdateInput = {};
    if (dto.name !== undefined) {
      const name = dto.name.trim();
      if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter a name');
      const clash = await this.repo.findTemplateByName(auth.outletId, name);
      if (clash && clash.id !== id) throw apiError(409, 'TEMPLATE_EXISTS', 'A template with this name exists');
      data.name = name;
    }
    if (dto.startTime !== undefined) data.startTime = dto.startTime;
    if (dto.endTime !== undefined) data.endTime = dto.endTime;
    if (dto.breakMinutes !== undefined) data.breakMinutes = dto.breakMinutes;
    if (dto.color !== undefined) data.color = dto.color?.trim() || null;
    if (dto.active !== undefined) data.active = dto.active;
    return toTemplateView(Object.keys(data).length ? await this.repo.updateTemplate(id, data) : current);
  }

  private checkTimes(start: string, end: string): void {
    if (parseHHMM(start) === parseHHMM(end)) throw apiError(400, 'TIME_INVALID', 'Start and end times must differ', { field: 'endTime' });
  }
}
