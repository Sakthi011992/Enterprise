import { Prisma } from '@prisma/client';
import { assertBalanced } from '../../accounting/accounting-math';
import { poolFigures, tipPayoutLines, weekWindow } from './tips-math';

const sumOf = (lines: any[], side: 'debit' | 'credit') => lines.reduce((a, l) => a.plus(l[side] ?? 0), new Prisma.Decimal(0)).toNumber();

describe('poolFigures', () => {
  it('the exit test: tips 31,200 + service 12,540, house keeps 20% of the service = pool 41,232', () => {
    const f = poolFigures(31200, 12540, 20);
    expect(f.houseShare.toNumber()).toBe(2508);
    expect(f.pool.toNumber()).toBe(41232);
  });

  it('rounds the house share to the paisa, half up', () => {
    const f = poolFigures(0, '100.05', 33);
    expect(f.houseShare.toString()).toBe('33.02');
    expect(f.pool.toString()).toBe('67.03');
  });

  it('house share 0 and 100', () => {
    expect(poolFigures(10, 100, 0).pool.toNumber()).toBe(110);
    expect(poolFigures(10, 100, 100).pool.toNumber()).toBe(10);
  });
});

describe('tipPayoutLines', () => {
  const f = poolFigures(31200, 12540, 20);

  it('the exit test journal: Dr tips, Dr service / Cr payroll, Cr service income', () => {
    const lines = tipPayoutLines({ figures: f, adjustments: [0, 0] });
    expect(lines.map((l) => [l.accountKey, l.debit ? 'Dr' : 'Cr', Number(l.debit ?? l.credit)])).toEqual([
      ['TIPS_PAYABLE', 'Dr', 31200],
      ['SERVICE_CHARGE', 'Dr', 12540],
      ['PAYROLL_PAYABLE', 'Cr', 41232],
      ['SERVICE_CHARGE_INCOME', 'Cr', 2508],
    ]);
    expect(() => assertBalanced(lines as any)).not.toThrow();
  });

  it('a positive adjustment is funded by the house: Dr service charge income, more payable', () => {
    const lines = tipPayoutLines({ figures: f, adjustments: [100, 0] });
    expect(Number(lines.find((l) => l.accountKey === 'PAYROLL_PAYABLE')!.credit)).toBe(41332);
    expect(Number(lines.find((l) => l.accountKey === 'SERVICE_CHARGE_INCOME' && l.debit)!.debit)).toBe(100);
    expect(sumOf(lines, 'debit')).toBe(sumOf(lines, 'credit'));
    expect(() => assertBalanced(lines as any)).not.toThrow();
  });

  it('a negative adjustment goes back to the house: Cr service charge income, less payable', () => {
    const lines = tipPayoutLines({ figures: f, adjustments: [-50] });
    expect(Number(lines.find((l) => l.accountKey === 'PAYROLL_PAYABLE')!.credit)).toBe(41182);
    expect(sumOf(lines, 'debit')).toBe(sumOf(lines, 'credit'));
  });

  it('balances with both signs and leaves out zero lines', () => {
    const lines = tipPayoutLines({ figures: poolFigures(0, 1000, 100), adjustments: [10.5, -3.25] });
    // tips 0 and house... pool 0: payable = 7.25; service Dr 1000, income Dr 10.5; Cr payable 7.25, house 1000, income 3.25
    expect(lines.some((l) => l.accountKey === 'TIPS_PAYABLE')).toBe(false);
    expect(sumOf(lines, 'debit')).toBe(1010.5);
    expect(sumOf(lines, 'credit')).toBe(1010.5);
    expect(() => assertBalanced(lines as any)).not.toThrow();
  });
});

describe('weekWindow', () => {
  it('runs from 05:00 Monday to 05:00 the next Monday (outlet time)', () => {
    const w = weekWindow('2026-11-16', 'Asia/Kolkata');
    expect(w.from.toISOString()).toBe(new Date('2026-11-16T05:00:00+05:30').toISOString());
    expect(w.to.toISOString()).toBe(new Date('2026-11-23T05:00:00+05:30').toISOString());
    expect(w.weekEnd).toBe('2026-11-22');
  });
});
