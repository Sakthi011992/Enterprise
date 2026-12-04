import { Injectable } from '@nestjs/common';
import { Prisma, ShiftTemplate, StaffProfile, Station } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for staff profiles, stations and shift templates. */
@Injectable()
export class StaffRepository {
  constructor(private prisma: PrismaService) {}

  // ---- profiles --------------------------------------------------------------------------------------------

  profilesByOutlet(outletId: string, includeInactive: boolean, db: Db = this.prisma) {
    return db.staffProfile.findMany({
      where: { outletId, ...(includeInactive ? {} : { active: true }) },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
    });
  }

  findProfile(id: string, outletId: string, db: Db = this.prisma) {
    return db.staffProfile.findFirst({ where: { id, outletId } });
  }

  findProfileByUser(userId: string, outletId: string, db: Db = this.prisma) {
    return db.staffProfile.findFirst({ where: { userId, outletId } });
  }

  profilesByIds(ids: string[], db: Db = this.prisma) {
    return ids.length ? db.staffProfile.findMany({ where: { id: { in: ids } } }) : Promise.resolve([] as StaffProfile[]);
  }

  createProfile(data: Prisma.StaffProfileUncheckedCreateInput) {
    return this.prisma.staffProfile.create({ data });
  }

  updateProfile(id: string, data: Prisma.StaffProfileUncheckedUpdateInput) {
    return this.prisma.staffProfile.update({ where: { id }, data });
  }

  // ---- stations --------------------------------------------------------------------------------------------

  listStations(outletId: string) {
    return this.prisma.station.findMany({ where: { outletId }, orderBy: [{ active: 'desc' }, { name: 'asc' }] });
  }

  findStation(id: string, outletId: string, db: Db = this.prisma) {
    return db.station.findFirst({ where: { id, outletId } });
  }

  findStationByName(outletId: string, name: string) {
    return this.prisma.station.findFirst({ where: { outletId, name } });
  }

  stationsByIds(ids: string[], db: Db = this.prisma) {
    return ids.length ? db.station.findMany({ where: { id: { in: ids } } }) : Promise.resolve([] as Station[]);
  }

  createStation(data: Prisma.StationUncheckedCreateInput) {
    return this.prisma.station.create({ data });
  }

  updateStation(id: string, data: Prisma.StationUncheckedUpdateInput) {
    return this.prisma.station.update({ where: { id }, data });
  }

  // ---- shift templates -------------------------------------------------------------------------------------

  listTemplates(outletId: string) {
    return this.prisma.shiftTemplate.findMany({ where: { outletId }, orderBy: [{ active: 'desc' }, { startTime: 'asc' }, { name: 'asc' }] });
  }

  findTemplate(id: string, outletId: string, db: Db = this.prisma) {
    return db.shiftTemplate.findFirst({ where: { id, outletId } });
  }

  findTemplateByName(outletId: string, name: string) {
    return this.prisma.shiftTemplate.findFirst({ where: { outletId, name } });
  }

  templatesByIds(ids: string[], db: Db = this.prisma) {
    return ids.length ? db.shiftTemplate.findMany({ where: { id: { in: ids } } }) : Promise.resolve([] as ShiftTemplate[]);
  }

  createTemplate(data: Prisma.ShiftTemplateUncheckedCreateInput) {
    return this.prisma.shiftTemplate.create({ data });
  }

  updateTemplate(id: string, data: Prisma.ShiftTemplateUncheckedUpdateInput) {
    return this.prisma.shiftTemplate.update({ where: { id }, data });
  }
}
