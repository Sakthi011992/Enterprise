import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { toDateOnly } from '../../../common/pricing/business-date';
import { AccountingConfigService } from '../../accounting-config/accounting-config.service';
import { tallyXml } from '../accounting-math';
import { BookScope } from '../book';
import { AccountLookup, ExportJournal, journalsCsv, partyKey, PartyLookup, toTallyVouchers } from './export-format';
import { ExportRepository } from './export.repository';

const MAX_RANGE_DAYS = 366;

export interface ExportFile {
  filename: string;
  contentType: string;
  body: string;
}

/** Tally XML and CSV journal exports (PLAN 2.7). */
@Injectable()
export class ExportService {
  constructor(
    private repo: ExportRepository,
    private config: AccountingConfigService,
  ) {}

  private range(from?: string, to?: string) {
    const ok = (v?: string): v is string => !!v && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(toDateOnly(v).getTime());
    if (!ok(from) || !ok(to)) throw apiError(400, 'DATE_RANGE_INVALID', 'from and to must be dates (YYYY-MM-DD)');
    const a = toDateOnly(from);
    const b = toDateOnly(to);
    if (a > b) throw apiError(400, 'DATE_RANGE_INVALID', 'from is after to');
    if ((b.getTime() - a.getTime()) / 86_400_000 > MAX_RANGE_DAYS) {
      throw apiError(400, 'RANGE_TOO_LONG', `Export at most ${MAX_RANGE_DAYS} days at a time`);
    }
    return { from, to, a, b };
  }

  private async load(a: Date, b: Date, book?: BookScope): Promise<{ journals: ExportJournal[]; accounts: AccountLookup; parties: PartyLookup }> {
    const journals = await this.repo.journalsBetween(a, b, book);
    const accountIds = [...new Set(journals.flatMap((j) => j.lines.map((l) => l.accountId)))];
    const vendorIds = new Set<string>();
    const customerIds = new Set<string>();
    for (const j of journals) {
      for (const l of j.lines) {
        if (!l.partyId) continue;
        if (l.partyType === 'VENDOR') vendorIds.add(l.partyId);
        else if (l.partyType === 'CUSTOMER') customerIds.add(l.partyId);
      }
    }
    const [accs, vendors, customers] = await Promise.all([
      this.repo.accountsByIds(accountIds),
      this.repo.vendorNames([...vendorIds]),
      this.repo.customerNames([...customerIds]),
    ]);
    const accounts: AccountLookup = new Map(
      accs.map((x): [string, { code: string; name: string; tallyName: string | null }] => [x.id, { code: x.code, name: x.name, tallyName: x.tallyName }]),
    );
    const parties: PartyLookup = new Map([
      ...vendors.map((v): [string, string] => [partyKey('VENDOR', v.id), v.name]),
      ...customers.map((c): [string, string] => [partyKey('CUSTOMER', c.id), c.name]),
    ]);
    return { journals, accounts, parties };
  }

  async tally(auth: AuthUser, from?: string, to?: string, book?: BookScope): Promise<ExportFile> {
    const r = this.range(from, to);
    const cfg = await this.config.get(auth.tenantId);
    const { journals, accounts, parties } = await this.load(r.a, r.b, book);
    return {
      filename: `tally-${r.from}-${r.to}.xml`,
      contentType: 'application/xml; charset=utf-8',
      body: tallyXml(toTallyVouchers(journals, accounts, parties), cfg.tally),
    };
  }

  async journalsCsv(_auth: AuthUser, from?: string, to?: string, book?: BookScope): Promise<ExportFile> {
    const r = this.range(from, to);
    const { journals, accounts, parties } = await this.load(r.a, r.b, book);
    return {
      filename: `journals-${r.from}-${r.to}.csv`,
      contentType: 'text/csv; charset=utf-8',
      body: journalsCsv(journals, accounts, parties),
    };
  }
}
