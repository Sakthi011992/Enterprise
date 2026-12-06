import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { ExportService } from './export.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string };
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function build() {
  const repo: any = {
    journalsBetween: jest.fn(async () => [
      {
        id: 'j1',
        number: 'JV-000001',
        date: new Date('2026-11-20T00:00:00Z'),
        source: 'DAY_CLOSE',
        narration: 'Day close',
        reversalOfId: null,
        lines: [
          { accountId: 'a-cash', debit: D(100), credit: D(0), partyType: null, partyId: null },
          { accountId: 'a-food', debit: D(0), credit: D(100), partyType: null, partyId: null },
        ],
      },
      {
        id: 'j2',
        number: 'JV-000002',
        date: new Date('2026-11-21T00:00:00Z'),
        source: 'BILL',
        narration: 'GRN',
        reversalOfId: null,
        lines: [
          { accountId: 'a-food', debit: D(50), credit: D(0), partyType: null, partyId: null },
          { accountId: 'a-cash', debit: D(0), credit: D(50), partyType: 'VENDOR', partyId: 'v1' },
        ],
      },
    ]),
    accountsByIds: jest.fn(async () => [
      { id: 'a-cash', code: '1010', name: 'Cash in drawer', tallyName: null },
      { id: 'a-food', code: '4100', name: 'Food sales', tallyName: 'Food Sales' },
    ]),
    vendorNames: jest.fn(async () => [{ id: 'v1', name: 'Sunrise Traders' }]),
    customerNames: jest.fn(async () => []),
  };
  const config: any = { get: jest.fn(async () => ({ tally: { companyName: 'Pilot', salesVoucherType: 'Sales', purchaseVoucherType: 'Purchase' } })) };
  return { svc: new ExportService(repo, config), repo };
}

describe('ExportService', () => {
  it('returns the Tally XML as tally-<from>-<to>.xml', async () => {
    const { svc, repo } = build();

    const file = await svc.tally(auth, '2026-11-01', '2026-11-30');

    expect(file.filename).toBe('tally-2026-11-01-2026-11-30.xml');
    expect(file.contentType).toContain('application/xml');
    expect(file.body).toContain('<SVCURRENTCOMPANY>Pilot</SVCURRENTCOMPANY>');
    expect(file.body).toContain('<LEDGERNAME>Sunrise Traders</LEDGERNAME>');
    expect(file.body).toContain('<LEDGERNAME>Food Sales</LEDGERNAME>');
    expect(file.body).toContain('<VOUCHERTYPENAME>Sales</VOUCHERTYPENAME>');
    expect(file.body).toContain('<VOUCHERTYPENAME>Purchase</VOUCHERTYPENAME>');
    expect(repo.journalsBetween).toHaveBeenCalledWith(new Date('2026-11-01T00:00:00Z'), new Date('2026-11-30T00:00:00Z'), undefined);
    expect(repo.vendorNames).toHaveBeenCalledWith(['v1']);
  });

  it('returns the CSV as an attachment', async () => {
    const { svc } = build();

    const file = await svc.journalsCsv(auth, '2026-11-01', '2026-11-30');

    expect(file.filename).toBe('journals-2026-11-01-2026-11-30.csv');
    expect(file.contentType).toContain('text/csv');
    expect(file.body.split('\r\n')).toHaveLength(6); // header + 4 lines + trailing break
    expect(file.body).toContain('Sunrise Traders');
  });

  it('passes the book to the journal query', async () => {
    const { svc, repo } = build();
    const book = { kind: 'outlet' as const, outletId: 'pol' };

    await svc.journalsCsv(auth, '2026-11-01', '2026-11-30', book);

    expect(repo.journalsBetween).toHaveBeenCalledWith(expect.any(Date), expect.any(Date), book);
  });

  it('refuses a missing, malformed, inverted or over-long range', async () => {
    const { svc, repo } = build();

    expect(codeOf(await svc.tally(auth, undefined, '2026-11-30').catch((e) => e)).code).toBe('DATE_RANGE_INVALID');
    expect(codeOf(await svc.tally(auth, '2026-13-45', '2026-11-30').catch((e) => e)).code).toBe('DATE_RANGE_INVALID');
    expect(codeOf(await svc.tally(auth, '2026-12-01', '2026-11-01').catch((e) => e)).code).toBe('DATE_RANGE_INVALID');
    expect(codeOf(await svc.journalsCsv(auth, '2024-01-01', '2026-11-30').catch((e) => e)).code).toBe('RANGE_TOO_LONG');
    expect(repo.journalsBetween).not.toHaveBeenCalled();
  });
});
