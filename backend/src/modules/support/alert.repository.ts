import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';

@Injectable()
export class AlertRepository {
  constructor(private prisma: PrismaService) {}

  create(data: { tenantId: string | null; kind: string; severity: 'P1' | 'P2' | 'P3'; title: string; detail: string | null }) {
    return this.prisma.platformAlert.create({ data });
  }

  markSent(id: string, at: Date) {
    return this.prisma.platformAlert.update({ where: { id }, data: { sentAt: at } });
  }

  list(take: number, unackedOnly: boolean) {
    return this.prisma.platformAlert.findMany({
      where: unackedOnly ? { acknowledgedAt: null } : {},
      orderBy: { createdAt: 'desc' },
      take,
    });
  }

  acknowledge(id: string, at: Date) {
    return this.prisma.platformAlert.updateMany({ where: { id, acknowledgedAt: null }, data: { acknowledgedAt: at } });
  }
}
