import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AccountingConfigRepository } from './accounting-config.repository';
import { AccountingConfigValue, accountingWithDefaults } from './accounting-config.types';
import { UpdateAccountingConfigDto } from './dto/accounting-config.dto';

const CACHE_MS = 5_000;

const invalid = (message: string, field: string) => apiError(400, 'ACCOUNTING_CONFIG_INVALID', message, { field });

/**
 * Per-tenant accounting configuration (PLAN 2.2). `get(tenantId)` is the accessor the ledger, payables, expenses
 * and export services use; it merges the defaults when the tenant has no row.
 */
@Injectable()
export class AccountingConfigService {
  private cache = new Map<string, { at: number; data: AccountingConfigValue }>();

  constructor(private repo: AccountingConfigRepository) {}

  async get(tenantId: string): Promise<AccountingConfigValue> {
    const hit = this.cache.get(tenantId);
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.data;
    const row = await this.repo.findConfig(tenantId);
    const data = accountingWithDefaults(row?.config);
    this.cache.set(tenantId, { at: Date.now(), data });
    return data;
  }

  async update(dto: UpdateAccountingConfigDto, auth: Pick<AuthUser, 'tenantId' | 'userId'>): Promise<AccountingConfigValue> {
    const next: AccountingConfigValue = {
      financialYearStartMonth: dto.financialYearStartMonth,
      revenueAccountByTaxClass: { ...dto.revenueAccountByTaxClass },
      expenseCategories: dto.expenseCategories.map((c) => ({ key: c.key, name: c.name.trim(), accountId: c.accountId })),
      cardFeeAccountKey: 'BANK_CHARGES',
      defaultPaymentTermsDays: dto.defaultPaymentTermsDays,
      lockRequiresPin: dto.lockRequiresPin,
      cashDifferenceTolerance: dto.cashDifferenceTolerance,
      tally: {
        companyName: dto.tally.companyName.trim(),
        salesVoucherType: dto.tally.salesVoucherType.trim(),
        purchaseVoucherType: dto.tally.purchaseVoucherType.trim(),
      },
    };

    const keys = next.expenseCategories.map((c) => c.key);
    if (new Set(keys).size !== keys.length) throw invalid('Expense category keys must be unique', 'expenseCategories');
    if (next.expenseCategories.some((c) => c.name.length === 0)) throw invalid('Expense category names cannot be blank', 'expenseCategories');
    if (!next.tally.salesVoucherType || !next.tally.purchaseVoucherType) {
      throw invalid('Tally voucher types cannot be blank', 'tally');
    }

    const taxClassIds = Object.keys(next.revenueAccountByTaxClass);
    const revenueIds = Object.values(next.revenueAccountByTaxClass);
    if (revenueIds.some((v) => typeof v !== 'string' || v.length === 0)) {
      throw invalid('Every mapped tax class needs a revenue account', 'revenueAccountByTaxClass');
    }
    const known = new Set(await this.repo.existingTaxClassIds(auth.tenantId, taxClassIds));
    const unknownClass = taxClassIds.find((id) => !known.has(id));
    if (unknownClass) throw invalid('Unknown tax class in the revenue mapping', 'revenueAccountByTaxClass');

    const ids = [...new Set([...revenueIds, ...next.expenseCategories.map((c) => c.accountId)])];
    const accounts = new Map((await this.repo.accountsByIds(auth.tenantId, ids)).map((a) => [a.id, a]));
    for (const id of revenueIds) {
      const a = accounts.get(id);
      if (!a || a.type !== 'INCOME' || a.isGroup || !a.active) {
        throw invalid('Revenue accounts must be active INCOME accounts', 'revenueAccountByTaxClass');
      }
    }
    for (const c of next.expenseCategories) {
      const a = accounts.get(c.accountId);
      if (!a || a.type !== 'EXPENSE' || a.isGroup || !a.active) {
        throw invalid('Expense categories must post to an active EXPENSE account', 'expenseCategories');
      }
    }

    await this.repo.upsertConfig(auth.tenantId, next as unknown as Prisma.InputJsonValue, auth.userId ?? null);
    this.cache.delete(auth.tenantId);
    return next;
  }
}
