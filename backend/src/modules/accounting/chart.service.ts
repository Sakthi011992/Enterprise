import { Injectable } from '@nestjs/common';
import { AccountType, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AccountingSetupService } from '../accounting-config/accounting-setup.service';
import { money } from './accounting-math';
import { AccountingRepository, AccountRow } from './accounting.repository';
import { BookScope } from './book';
import { toLedgerDate } from './ledger.service';
import { CreateAccountDto, UpdateAccountDto } from './dto/ledger.dto';

const ZERO = new Prisma.Decimal(0);

/** Debit-normal accounts show debit - credit; the others credit - debit. */
export const isDebitNormal = (t: AccountType): boolean => t === 'ASSET' || t === 'EXPENSE';

export interface AccountNode {
  id: string;
  code: string;
  name: string;
  type: AccountType;
  parentId: string | null;
  isGroup: boolean;
  systemKey: string | null;
  tallyName: string | null;
  active: boolean;
  /** Natural-side balance as "1234.50" (negative when the account sits on its abnormal side). Groups roll up their children. */
  balance: string;
  debit: string;
  credit: string;
  children: AccountNode[];
}

const view = (a: AccountRow) => ({
  id: a.id,
  code: a.code,
  name: a.name,
  type: a.type,
  parentId: a.parentId,
  isGroup: a.isGroup,
  systemKey: a.systemKey,
  tallyName: a.tallyName,
  active: a.active,
});

/** Chart of accounts: the tree with balances, and add / edit (never delete). */
@Injectable()
export class ChartService {
  constructor(
    private repo: AccountingRepository,
    private setup: AccountingSetupService,
  ) {}

  /** GET /accounting/accounts: the whole chart as a tree with balances as of `asOf` (default: everything posted). */
  async tree(auth: Pick<AuthUser, 'tenantId'>, q: { asOf?: string; outletId?: string }, book?: BookScope): Promise<{ asOf: string | null; data: AccountNode[] }> {
    await this.setup.ensureChart(auth.tenantId);
    const accounts = await this.repo.listAccounts(auth.tenantId);
    const balances = await this.repo.balancesByAccount(auth.tenantId, {
      ...(q.asOf ? { to: toLedgerDate(q.asOf) } : {}),
      ...(q.outletId ? { outletId: q.outletId } : {}),
      ...(book ? { book } : {}),
    });
    return { asOf: q.asOf ?? null, data: buildTree(accounts, new Map(balances.map((b) => [b.accountId, b]))) };
  }

  /** POST /accounting/accounts. The parent must have the same type. System keys can't be set. */
  async create(dto: CreateAccountDto, auth: Pick<AuthUser, 'tenantId'>) {
    await this.setup.ensureChart(auth.tenantId);
    const code = dto.code.trim();
    if (await this.repo.findAccountByCode(auth.tenantId, code)) {
      throw apiError(409, 'ACCOUNT_CODE_EXISTS', `Account code ${code} is already used`, { code });
    }
    if (dto.parentId) await this.assertParent(auth.tenantId, null, dto.parentId, dto.type);
    const created = await this.repo.createAccount({
      tenantId: auth.tenantId,
      code,
      name: dto.name.trim(),
      type: dto.type,
      parentId: dto.parentId ?? null,
      isGroup: dto.isGroup === true,
      tallyName: dto.tallyName?.trim() ? dto.tallyName.trim() : null,
    });
    return view(created);
  }

  /**
   * PATCH /accounting/accounts/:id. System accounts (those with a system key) can be renamed, renumbered and given
   * a Tally name, but never retyped (`ACCOUNT_SYSTEM_PROTECTED`) or deactivated. An account with postings keeps its
   * type (`ACCOUNT_HAS_POSTINGS`); one with a non-zero balance stays active (`ACCOUNT_HAS_BALANCE`).
   */
  async update(id: string, dto: UpdateAccountDto, auth: Pick<AuthUser, 'tenantId'>) {
    const account = await this.repo.findAccount(auth.tenantId, id);
    if (!account) throw apiError(404, 'ACCOUNT_NOT_FOUND', 'Account not found');

    const data: Parameters<AccountingRepository['updateAccount']>[1] = {};
    if (dto.name !== undefined) {
      const name = dto.name.trim();
      if (!name) throw apiError(400, 'VALIDATION_FAILED', 'The name cannot be blank', { field: 'name' });
      data.name = name;
    }
    if (dto.code !== undefined && dto.code.trim() !== account.code) {
      const code = dto.code.trim();
      if (await this.repo.findAccountByCode(auth.tenantId, code)) {
        throw apiError(409, 'ACCOUNT_CODE_EXISTS', `Account code ${code} is already used`, { code });
      }
      data.code = code;
    }
    if (dto.tallyName !== undefined) data.tallyName = dto.tallyName && dto.tallyName.trim() ? dto.tallyName.trim() : null;

    const nextType = dto.type ?? account.type;
    if (nextType !== account.type) {
      if (account.systemKey) throw apiError(409, 'ACCOUNT_SYSTEM_PROTECTED', 'A system account cannot change type');
      if (await this.repo.accountHasPostings(auth.tenantId, id)) {
        throw apiError(409, 'ACCOUNT_HAS_POSTINGS', 'An account with postings cannot change type');
      }
      data.type = nextType;
    }

    if (dto.parentId !== undefined) {
      if (dto.parentId === null) data.parentId = null;
      else {
        await this.assertParent(auth.tenantId, id, dto.parentId, nextType);
        data.parentId = dto.parentId;
      }
    }

    if (dto.active === false && account.active) {
      if (account.systemKey) throw apiError(409, 'ACCOUNT_SYSTEM_PROTECTED', 'A system account cannot be deactivated');
      const balances = await this.repo.balancesByAccount(auth.tenantId, {});
      const b = balances.find((x) => x.accountId === id);
      if (b && !money(b.debit).minus(money(b.credit)).isZero()) {
        throw apiError(409, 'ACCOUNT_HAS_BALANCE', 'An account with a balance cannot be deactivated', {
          balance: money(b.debit).minus(money(b.credit)).toFixed(2),
        });
      }
      data.active = false;
    } else if (dto.active === true) {
      data.active = true;
    }

    if (Object.keys(data).length === 0) return view(account);
    return view(await this.repo.updateAccount(id, data));
  }

  /** The parent exists, has the account's type, is not the account itself or one of its descendants. */
  private async assertParent(tenantId: string, selfId: string | null, parentId: string, type: AccountType): Promise<void> {
    if (parentId === selfId) throw apiError(400, 'ACCOUNT_PARENT_INVALID', 'An account cannot be its own parent');
    const all = await this.repo.listAccounts(tenantId);
    const byId = new Map(all.map((a) => [a.id, a]));
    const parent = byId.get(parentId);
    if (!parent) throw apiError(400, 'ACCOUNT_PARENT_INVALID', 'Parent account not found');
    if (parent.type !== type) throw apiError(400, 'ACCOUNT_PARENT_INVALID', 'The parent must have the same account type');
    for (let cur: AccountRow | undefined = parent; cur; cur = cur.parentId ? byId.get(cur.parentId) : undefined) {
      if (selfId && cur.id === selfId) throw apiError(400, 'ACCOUNT_PARENT_INVALID', 'The parent cannot be one of the account\'s own sub-accounts');
    }
  }
}

/** Builds the nested tree (children ordered by code) with rolled-up balances. Exported for the spec. */
export function buildTree(
  accounts: AccountRow[],
  balances: Map<string, { debit: Prisma.Decimal; credit: Prisma.Decimal }>,
): AccountNode[] {
  const nodes = new Map<string, AccountNode & { dr: Prisma.Decimal; cr: Prisma.Decimal }>();
  for (const a of accounts) {
    const b = balances.get(a.id);
    nodes.set(a.id, { ...view(a), balance: '0.00', debit: '0.00', credit: '0.00', children: [], dr: money(b?.debit ?? ZERO), cr: money(b?.credit ?? ZERO) });
  }
  const roots: (AccountNode & { dr: Prisma.Decimal; cr: Prisma.Decimal })[] = [];
  const sorted = [...nodes.values()].sort((x, y) => (x.code < y.code ? -1 : x.code > y.code ? 1 : 0));
  for (const n of sorted) {
    const parent = n.parentId ? nodes.get(n.parentId) : undefined;
    if (parent) parent.children.push(n);
    else roots.push(n);
  }
  const roll = (n: AccountNode & { dr: Prisma.Decimal; cr: Prisma.Decimal }): void => {
    for (const c of n.children as (AccountNode & { dr: Prisma.Decimal; cr: Prisma.Decimal })[]) {
      roll(c);
      n.dr = n.dr.plus(c.dr);
      n.cr = n.cr.plus(c.cr);
    }
    n.debit = n.dr.toFixed(2);
    n.credit = n.cr.toFixed(2);
    n.balance = (isDebitNormal(n.type) ? n.dr.minus(n.cr) : n.cr.minus(n.dr)).toFixed(2);
  };
  roots.forEach(roll);
  // The helper fields are not part of the contract.
  const strip = (n: AccountNode & { dr?: Prisma.Decimal; cr?: Prisma.Decimal }): AccountNode => {
    const { dr: _dr, cr: _cr, ...rest } = n;
    return { ...rest, children: (rest.children as (AccountNode & { dr?: Prisma.Decimal; cr?: Prisma.Decimal })[]).map(strip) };
  };
  return roots.map(strip);
}
