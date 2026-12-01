import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import {
  AccountingConfigValue,
  DEFAULT_ACCOUNTING_CONFIG,
  DEFAULT_EXPENSE_CATEGORIES,
  accountingWithDefaults,
} from './accounting-config.types';
import { AccountRow, AccountingConfigRepository } from './accounting-config.repository';
import { DEFAULT_CHART } from './default-chart';

/**
 * Seeds a tenant's chart of accounts and accounting config (docs/phase-7/PLAN.md 2.2 and 2.3).
 *
 * `ensureChart` is idempotent and only ever adds: system accounts are matched by `systemKey` and groups by `code`,
 * so renamed accounts, user-added accounts and a saved config are left alone. It is called by the seed and lazily
 * on first accounting access (the config controller, and A-B's ledger service via `ensureChart(tenantId)`).
 */
@Injectable()
export class AccountingSetupService {
  /** Tenants whose chart this process has already verified (cheap guard for the lazy calls). */
  private ready = new Set<string>();

  constructor(private repo: AccountingConfigRepository) {}

  async ensureChart(tenantId: string): Promise<void> {
    if (this.ready.has(tenantId)) return;

    const existing = await this.repo.listAccounts(tenantId);
    const bySystemKey = new Map<string, AccountRow>();
    const byCode = new Map<string, AccountRow>();
    for (const a of existing) {
      if (a.systemKey) bySystemKey.set(a.systemKey, a);
      byCode.set(a.code, a);
    }
    /** Id of the account a definition resolved to (existing or created), by code. */
    const idByDefCode = new Map<string, string>();

    for (const def of DEFAULT_CHART) {
      const found = def.systemKey ? bySystemKey.get(def.systemKey) : byCode.get(def.code);
      if (found) {
        idByDefCode.set(def.code, found.id);
        continue;
      }
      const parentId = def.parentCode ? idByDefCode.get(def.parentCode) ?? null : null;
      const created = await this.repo.createAccount({
        tenantId,
        code: def.code,
        name: def.name,
        type: def.type,
        isGroup: def.isGroup === true,
        systemKey: def.systemKey ?? null,
        parentId,
      });
      idByDefCode.set(def.code, created.id);
      if (def.systemKey) bySystemKey.set(def.systemKey, created);
      byCode.set(def.code, created);
    }

    const row = await this.repo.findConfig(tenantId);
    const accountIdByKey = new Map<string, string>();
    for (const [k, a] of bySystemKey) accountIdByKey.set(k, a.id);

    if (!row) {
      await this.repo.upsertConfig(tenantId, this.withCategoryAccounts(DEFAULT_ACCOUNTING_CONFIG, accountIdByKey) as unknown as Prisma.InputJsonValue, null);
    } else {
      // Fill category account ids that are still blank (a row written before the chart existed); never overwrite.
      const merged = accountingWithDefaults(row.config);
      const filled = this.withCategoryAccounts(merged, accountIdByKey);
      if (JSON.stringify(filled.expenseCategories) !== JSON.stringify(merged.expenseCategories)) {
        await this.repo.upsertConfig(tenantId, filled as unknown as Prisma.InputJsonValue, null);
      }
    }
    this.ready.add(tenantId);
  }

  /** Default categories (matched by key) get their `EXP_<KEY>` account when `accountId` is blank. */
  private withCategoryAccounts(cfg: AccountingConfigValue, accountIdByKey: Map<string, string>): AccountingConfigValue {
    const systemKeyByCategory = new Map(DEFAULT_EXPENSE_CATEGORIES.map((c) => [c.key, c.systemKey]));
    return {
      ...cfg,
      expenseCategories: cfg.expenseCategories.map((c) => {
        if (c.accountId) return { ...c };
        const sk = systemKeyByCategory.get(c.key);
        return { ...c, accountId: (sk && accountIdByKey.get(sk)) || '' };
      }),
    };
  }
}
