import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../../prisma/prisma.service';

/** Lookups for the simulator. Only this class touches Prisma for it. */
@Injectable()
export class SimulatorRepository {
  constructor(private prisma: PrismaService) {}

  findChannel(id: string, outletId: string) {
    return this.prisma.onlineChannel.findFirst({ where: { id, outletId } });
  }

  findChannelById(id: string) {
    return this.prisma.onlineChannel.findFirst({ where: { id } });
  }

  findOrder(id: string, outletId: string) {
    return this.prisma.onlineOrder.findFirst({ where: { id, outletId } });
  }

  outletCode(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { code: true } });
  }
}
