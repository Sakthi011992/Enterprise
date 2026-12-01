import { Injectable } from '@nestjs/common';
import { AccountType, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

export interface AccountRow {
  id: string;
  code: string;
  name: string;
  type: AccountType;
  isGroup: boolean;
  active: boolean;
  systemKey: string | null;
  parentId: string | null;
}

export interface NewAccount {
  tenantId: string;
  code: string;
  name: string;
  type: AccountType;
  isGroup: boolean;
  systemKey: string | null;
  parentId: string | null;
}

@Injectable()
export class AccountingConfigRepository {
  constructor(private prisma: PrismaService) {}

  findConfig(tenantId: string) {
    return this.prisma.accountingConfig.findUnique({ where: { tenantId } });
  }

  upsertConfig(tenantId: string, config: Prisma.InputJsonValue, updatedById: string | null) {
    return this.prisma.accountingConfig.upsert({
      where: { tenantId },
      create: { tenantId, config, updatedById },
      update: { config, updatedById },
    });
  }

  listAccounts(tenantId: string): Promise<AccountRow[]> {
    return this.prisma.ledgerAccount.findMany({
      where: { tenantId },
      select: { id: true, code: true, name: true, type: true, isGroup: true, active: true, systemKey: true, parentId: true },
      orderBy: { code: 'asc' },
    });
  }

  accountsByIds(tenantId: string, ids: string[]): Promise<AccountRow[]> {
    return this.prisma.ledgerAccount.findMany({
      where: { tenantId, id: { in: ids } },
      select: { id: true, code: true, name: true, type: true, isGroup: true, active: true, systemKey: true, parentId: true },
    });
  }

  async createAccount(data: NewAccount): Promise<AccountRow> {
    return this.prisma.ledgerAccount.create({
      data,
      select: { id: true, code: true, name: true, type: true, isGroup: true, active: true, systemKey: true, parentId: true },
    });
  }

  /** Ids of the tax classes (of this tenant) among `ids`. */
  async existingTaxClassIds(tenantId: string, ids: string[]): Promise<string[]> {
    if (ids.length === 0) return [];
    const rows = await this.prisma.taxClass.findMany({ where: { tenantId, id: { in: ids } }, select: { id: true } });
    return rows.map((r) => r.id);
  }
}
