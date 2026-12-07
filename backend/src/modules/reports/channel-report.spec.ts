import { Prisma } from '@prisma/client';
import { HttpException } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { buildChannelReport, ChannelReportInput } from './channel-report';
import { ChannelReportService } from './channel-report.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

const input = (over: Partial<ChannelReportInput> = {}): ChannelReportInput => ({
  from: '2026-12-01',
  to: '2026-12-07',
  paid: [
    { source: 'AGGREGATOR', channelKind: 'SWIGGY', grandTotal: D('1195.00') },
    { source: 'ONLINE', channelKind: 'OWN', grandTotal: D('777.00') },
    { source: 'POS', channelKind: null, grandTotal: D('500.00') },
    { source: 'POS', channelKind: null, grandTotal: D('250.00') },
    { source: 'GUEST_QR', channelKind: null, grandTotal: D('300.00') },
  ],
  voided: [{ source: 'POS', channelKind: null, grandTotal: D('90.00') }],
  onlineCancelled: [{ kind: 'ZOMATO', total: D('400.00') }, { kind: 'OWN', total: D('120.00') }],
  settlements: [
    { channelKind: 'SWIGGY', periodFrom: '2026-12-01', periodTo: '2026-12-07', commission: D('263.00'), deductions: D('59.34') },
  ],
  ...over,
});

describe('buildChannelReport', () => {
  it('exit test: Swiggy 1 order 1,195, own 1 order 777, commission 22.0 %, net realisation 73.0 %', () => {
    const { data } = buildChannelReport(input());
    const swiggy = data.find((r) => r.channel === 'SWIGGY')!;
    expect(swiggy).toEqual({
      channel: 'SWIGGY', orders: 1, net: '1195.00', avg: '1195.00', cancelled: 0, cancelledValue: '0.00',
      commission: '263.00', deductions: '59.34', commissionPercent: '22.0', realisationPercent: '73.0',
    });
    const own = data.find((r) => r.channel === 'OWN')!;
    expect([own.orders, own.net, own.cancelled, own.cancelledValue]).toEqual([1, '777.00', 1, '120.00']);
    expect([own.commission, own.deductions, own.commissionPercent, own.realisationPercent]).toEqual([null, null, null, null]);
  });

  it('always returns the five channels in a fixed order, zeros included', () => {
    expect(buildChannelReport(input({ paid: [], voided: [], onlineCancelled: [], settlements: [] })).data.map((r) => [r.channel, r.orders, r.net, r.avg])).toEqual([
      ['POS', 0, '0.00', '0.00'], ['QR', 0, '0.00', '0.00'], ['SWIGGY', 0, '0.00', '0.00'], ['ZOMATO', 0, '0.00', '0.00'], ['OWN', 0, '0.00', '0.00'],
    ]);
  });

  it('averages, and counts cancellations of POS (voided orders) and of online orders never accepted', () => {
    const { data } = buildChannelReport(input());
    const pos = data.find((r) => r.channel === 'POS')!;
    expect([pos.orders, pos.net, pos.avg, pos.cancelled, pos.cancelledValue]).toEqual([2, '750.00', '375.00', 1, '90.00']);
    const zomato = data.find((r) => r.channel === 'ZOMATO')!;
    expect([zomato.orders, zomato.cancelled, zomato.cancelledValue, zomato.commission]).toEqual([0, 1, '400.00', null]);
  });

  it('a settlement overlapping the window counts pro rata by days (3 of 7 days)', () => {
    const r = buildChannelReport(input({ from: '2026-12-05', to: '2026-12-20' })).data.find((x) => x.channel === 'SWIGGY')!;
    // 3 of 7 days inside: 263 * 3/7 = 112.71
    expect(r.commission).toBe('112.71');
    expect(r.deductions).toBe('25.43');
  });

  it('a window before or after the settlement gets none; the channel then has no commission at all', () => {
    const r = buildChannelReport(input({ from: '2026-12-08', to: '2026-12-20' })).data.find((x) => x.channel === 'SWIGGY')!;
    expect([r.commission, r.commissionPercent, r.realisationPercent]).toEqual([null, null, null]);
  });

  it('commission with no sales in the window gives no percentages', () => {
    const r = buildChannelReport(input({ paid: [] })).data.find((x) => x.channel === 'SWIGGY')!;
    expect([r.commission, r.commissionPercent, r.realisationPercent]).toEqual(['263.00', null, null]);
  });

  it('adds several settlements of a channel, and ignores an own-ordering one', () => {
    const r = buildChannelReport(
      input({
        settlements: [
          { channelKind: 'SWIGGY', periodFrom: '2026-12-01', periodTo: '2026-12-03', commission: D(100), deductions: D(10) },
          { channelKind: 'SWIGGY', periodFrom: '2026-12-04', periodTo: '2026-12-07', commission: D(163), deductions: D('49.34') },
          { channelKind: 'OWN', periodFrom: '2026-12-01', periodTo: '2026-12-07', commission: D(999), deductions: D(0) },
        ],
      }),
    );
    const swiggy = r.data.find((x) => x.channel === 'SWIGGY')!;
    expect([swiggy.commission, swiggy.deductions, swiggy.commissionPercent, swiggy.realisationPercent]).toEqual(['263.00', '59.34', '22.0', '73.0']);
    expect(r.data.find((x) => x.channel === 'OWN')!.commission).toBeNull();
  });

  it('totals add the channels', () => {
    const { totals } = buildChannelReport(input());
    expect(totals).toEqual({
      orders: 5, net: '3022.00', avg: '604.40', cancelled: 3, cancelledValue: '610.00', commission: '263.00', deductions: '59.34',
    });
    expect(buildChannelReport(input({ paid: [], voided: [], onlineCancelled: [], settlements: [] })).totals).toEqual({
      orders: 0, net: '0.00', avg: '0.00', cancelled: 0, cancelledValue: '0.00', commission: null, deductions: null,
    });
  });
});

describe('ChannelReportService', () => {
  const rows = {
    paid: [{ source: 'AGGREGATOR', channelId: 'ch-sw', grandTotal: D('1195.00') }, { source: 'ONLINE', channelId: 'ch-own', grandTotal: D('777.00') }],
    voided: [] as any[],
    cancelled: [] as any[],
    settlements: [{
      channelId: 'ch-sw', periodFrom: new Date('2026-12-01T00:00:00Z'), periodTo: new Date('2026-12-07T00:00:00Z'),
      commission: D('263.00'), commissionGst: D('47.34'), tds: D('12.00'), otherDeductions: D(0),
    }],
  };
  const build = () => {
    const repo: any = {
      outletTimezone: jest.fn(async () => 'Asia/Kolkata'),
      paidOrdersIn: jest.fn(async () => rows.paid),
      voidedOrdersIn: jest.fn(async () => rows.voided),
      cancelledOnlineIn: jest.fn(async () => rows.cancelled),
      channelKinds: jest.fn(async () => [{ id: 'ch-sw', kind: 'SWIGGY' }, { id: 'ch-own', kind: 'OWN' }]),
      settlementsOverlapping: jest.fn(async () => rows.settlements),
    };
    return { svc: new ChannelReportService(repo), repo };
  };
  const code = async (p: Promise<unknown>) => {
    try {
      await p;
    } catch (e) {
      return ((e as HttpException).getResponse() as { code: string }).code;
    }
    return 'NO_ERROR';
  };

  it('end to end: Swiggy 1,195 at 22.0 % / 73.0 %, own 777', async () => {
    const { svc, repo } = build();
    const r = await svc.get(auth, '2026-12-01', '2026-12-07');
    const swiggy = r.data.find((x) => x.channel === 'SWIGGY')!;
    expect([swiggy.orders, swiggy.net, swiggy.commissionPercent, swiggy.realisationPercent]).toEqual([1, '1195.00', '22.0', '73.0']);
    expect(r.data.find((x) => x.channel === 'OWN')!.net).toBe('777.00');
    const [, start, end] = repo.paidOrdersIn.mock.calls[0];
    expect([(start as Date).toISOString(), (end as Date).toISOString()]).toEqual(['2026-11-30T23:30:00.000Z', '2026-12-07T23:30:00.000Z']);
  });

  it('validates the period', async () => {
    const { svc } = build();
    expect(await code(svc.get(auth, '2026-12-08', '2026-12-01'))).toBe('PERIOD_INVALID');
    expect(await code(svc.get(auth, '2026-02-30x', '2026-12-01'))).toBe('PERIOD_INVALID');
    expect(await code(svc.get(auth, '2024-01-01', '2026-12-01'))).toBe('PERIOD_TOO_LONG');
  });
});
