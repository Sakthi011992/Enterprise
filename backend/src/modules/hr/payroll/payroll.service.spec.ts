import * as ExcelJS from 'exceljs';
import { AttendanceService } from '../attendance/attendance.service';
import { at, auth, cfg, codeOf, configSvc, D, ev, FakeAttendanceRepo, shift, staff } from '../attendance/attendance-test-kit';
import { PayrollService, shortDate } from './payroll.service';

const FROM = '2026-11-16';
const TO = '2026-11-22';
const NOW = at('12:00', '2026-11-24');
const Q = { from: FROM, to: TO };

function setup(config = cfg()) {
  const attRepo = new FakeAttendanceRepo();
  const cfgSvc = configSvc(config);
  const attendance = new AttendanceService(attRepo as any, cfgSvc, {} as any, { record: async () => undefined } as any);
  const pools: any[] = [
    {
      id: 'pool1', outletId: 'o1', weekStart: new Date('2026-11-16T00:00:00.000Z'), status: 'LOCKED',
      lines: [{ staffId: 's-meera', amount: D(100), adjustment: D(10) }, { staffId: 's-arun', amount: D(50), adjustment: D(0) }],
    },
  ];
  const tips = { lockedPoolsEndingBetween: jest.fn(async (_o: string[], from: string, to: string) => pools.filter((p) => {
    const end = new Date(p.weekStart.getTime() + 6 * 86_400_000).toISOString().slice(0, 10);
    return end >= from && end <= to;
  })) };
  const repo = { userOutlets: jest.fn(async (_u: string, ids: string[]) => [{ id: 'o1', name: 'Main', timezone: 'Asia/Kolkata' }].filter((o) => ids.includes(o.id))) };
  const svc = new PayrollService(repo as any, attendance, attRepo as any, tips as any, cfgSvc);

  attRepo.shifts = [shift('r', 's-ravi', '2026-11-21', '19:00', '02:00')];
  attRepo.events = [
    ev('s-meera', 'CLOCK_IN', at('18:00', '2026-11-20')), ev('s-meera', 'CLOCK_OUT', at('04:00', '2026-11-21')), // 10 h: 1 h daily overtime
    ev('s-arun', 'CLOCK_IN', at('18:00', '2026-11-16')), // never clocked out
  ];
  attRepo.leaves = [{ id: 'l1', staffId: 's-lena', typeKey: 'sick', fromDate: '2026-11-18', toDate: '2026-11-18', days: D(1), status: 'APPROVED' }];
  return { svc, attRepo, tips, repo };
}

describe('preview', () => {
  it('lists per-staff days, worked hours (breaks deducted), overtime, leave and the locked tips share', async () => {
    const { svc, attRepo } = setup();
    attRepo.events.push(ev('s-arun', 'CLOCK_OUT', at('23:00', '2026-11-16'))); // fixes the blocker: 5 h
    const p = await svc.preview(auth, Q, NOW);
    expect(p).toMatchObject({ staffCount: 4, hours: 15, overtime: 1, tipsAndService: 160, blockers: [] });
    const row = (n: string) => p.rows.find((r) => r.name === n)!;
    expect(row('Meera')).toMatchObject({ presentDays: 1, absentDays: 0, hours: 10, overtimeHours: 1, tipsAndService: 110, periodDays: 7, outlet: 'Main' });
    expect(row('Arun')).toMatchObject({ presentDays: 1, hours: 5, tipsAndService: 50 });
    expect(row('Ravi')).toMatchObject({ presentDays: 0, absentDays: 1 });
    expect(row('Lena')).toMatchObject({ paidLeaveDays: 1, unpaidLeaveDays: 0, absentDays: 0 });
    expect(p.rows.map((r) => r.name)).toEqual(['Arun', 'Lena', 'Meera', 'Ravi']);
  });

  it('missing clock-outs are blockers with the staff, date and kind', async () => {
    const { svc } = setup();
    const p = await svc.preview(auth, Q, NOW);
    expect(p.blockers).toEqual([{ staffId: 's-arun', name: 'Arun', outletId: 'o1', date: '2026-11-16', kind: 'MISSING_CLOCK_OUT' }]);
    expect(p.rows.find((r) => r.name === 'Arun')!.hours).toBe(0);
  });

  it('a session still open inside its shift window is not a blocker', async () => {
    const { svc, attRepo } = setup();
    attRepo.events = [ev('s-meera', 'CLOCK_IN', at('18:00', '2026-11-22'))];
    const p = await svc.preview(auth, Q, at('22:00', '2026-11-22'));
    expect(p.blockers).toEqual([]);
  });

  it('leaves out inactive staff with nothing in the period, keeps inactive ones that have data', async () => {
    const { svc, attRepo } = setup();
    attRepo.staff = [...attRepo.staff.map((s) => (s.id === 's-lena' ? { ...s, active: false } : s)), staff('s-old', 'Old', 'waiter', { active: false })];
    const names = (await svc.preview(auth, Q, NOW)).rows.map((r) => r.name);
    expect(names).toContain('Lena'); // has leave
    expect(names).not.toContain('Old');
  });

  it('counts unpaid leave types separately and half days as 0.5', async () => {
    const { svc, attRepo } = setup(cfg({ leaveTypes: [{ key: 'lop', name: 'Loss of pay', perYear: 0, paid: false }, { key: 'sick', name: 'Sick', perYear: 6, paid: true }] }));
    attRepo.leaves = [
      { id: 'a', staffId: 's-lena', typeKey: 'lop', fromDate: '2026-11-17', toDate: '2026-11-18', days: D(2), status: 'APPROVED' },
      { id: 'b', staffId: 's-lena', typeKey: 'sick', fromDate: '2026-11-19', toDate: '2026-11-19', days: D(0.5), status: 'APPROVED' },
    ];
    const lena = (await svc.preview(auth, Q, NOW)).rows.find((r) => r.name === 'Lena')!;
    expect(lena).toMatchObject({ unpaidLeaveDays: 2, paidLeaveDays: 0.5 });
  });

  it('tips of a week belong to the period that contains the last day of the week', async () => {
    const { svc } = setup();
    const next = await svc.preview(auth, { from: '2026-11-23', to: '2026-11-29' }, NOW);
    expect(next.tipsAndService).toBe(0);
  });

  it('weekly overtime reaches the period even when the week starts before it', async () => {
    const { svc, attRepo } = setup();
    attRepo.events = [];
    attRepo.leaves = [];
    for (const d of ['16', '17', '18', '19', '20', '21']) {
      attRepo.events.push(ev('s-meera', 'CLOCK_IN', at('10:00', `2026-11-${d}`)), ev('s-meera', 'CLOCK_OUT', at('19:00', `2026-11-${d}`))); // 6 x 9 h = 54 h
    }
    const whole = await svc.preview(auth, Q, NOW);
    expect(whole.rows.find((r) => r.name === 'Meera')!.overtimeHours).toBe(6);
    // the 6 h of weekly overtime sit on Saturday 21st, so a period starting on the 20th still has them
    const part = await svc.preview(auth, { from: '2026-11-20', to: '2026-11-22' }, NOW);
    expect(part.rows.find((r) => r.name === 'Meera')!.overtimeHours).toBe(6);
  });

  it('validates the range and the outlets', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.preview(auth, { from: TO, to: FROM }, NOW))).code).toBe('RANGE_INVALID');
    expect((await codeOf(svc.preview(auth, { from: '2026-01-01', to: '2026-12-31' }, NOW))).code).toBe('RANGE_TOO_LARGE');
    expect((await codeOf(svc.preview(auth, { ...Q, outletIds: ['o1', 'o9'] }, NOW))).code).toBe('NO_OUTLET_ACCESS');
  });
});

describe('export', () => {
  it('is blocked while clock-outs are missing, naming who and when', async () => {
    const { svc } = setup();
    const r = await codeOf(svc.export(auth, Q, NOW));
    expect(r).toMatchObject({ status: 409, code: 'PAYROLL_BLOCKED' });
    expect(r.details.blockers).toHaveLength(1);
    expect((r.raw as any).getResponse().message).toBe('1 staff has missing clock-outs (Arun 16 Nov)');
  });

  it('names several people in the message', async () => {
    const { svc, attRepo } = setup();
    attRepo.events.push(ev('s-lena', 'CLOCK_IN', at('18:00', '2026-11-18')));
    const r = await codeOf(svc.export(auth, Q, NOW));
    expect((r.raw as any).getResponse().message).toBe('2 staff have missing clock-outs (Arun 16 Nov, Lena 18 Nov)');
  });

  describe('once fixed', () => {
    const fixed = async () => {
      const s = setup();
      s.attRepo.events.push(ev('s-arun', 'CLOCK_OUT', at('23:00', '2026-11-16')));
      return s;
    };

    it('xlsx: a workbook with the generic columns, one row per staff member', async () => {
      const { svc } = await fixed();
      const f = await svc.export(auth, { ...Q, format: 'xlsx' }, NOW);
      expect(f.filename).toBe('payroll-2026-11-16-to-2026-11-22.xlsx');
      expect(f.contentType).toContain('spreadsheetml');
      const wb = new ExcelJS.Workbook();
      // exceljs types its Buffer differently from @types/node; pass the bytes as an ArrayBuffer.
      const bytes = f.body as Buffer;
      await wb.xlsx.load(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer);
      const ws = wb.getWorksheet('Payroll')!;
      expect(ws.getRow(1).values).toEqual(expect.arrayContaining(['Name', 'Hours worked', 'Overtime hours', 'Tips & service share']));
      expect(ws.rowCount).toBe(5);
      const header = (ws.getRow(1).values as any[]).slice(1);
      const meera = (ws.getRow(4).values as any[]).slice(1);
      expect(meera[header.indexOf('Name')]).toBe('Meera');
      expect(meera[header.indexOf('Hours worked')]).toBe(10);
      expect(meera[header.indexOf('Overtime hours')]).toBe(1);
      expect(meera[header.indexOf('Tips & service share')]).toBe(110);
    });

    it('defaults to xlsx', async () => {
      const { svc } = await fixed();
      expect((await svc.export(auth, Q, NOW)).filename.endsWith('.xlsx')).toBe(true);
    });

    it('tally: attendance-import CSV in long format dated the last day of the period', async () => {
      const { svc } = await fixed();
      const f = await svc.export(auth, { ...Q, format: 'tally' }, NOW);
      expect(f.filename).toBe('payroll-2026-11-16-to-2026-11-22-tally.csv');
      const lines = (f.body as string).trim().split('\r\n');
      expect(lines[0]).toBe('Date,Employee Name,Attendance/Production Type,Value');
      expect(lines).toContain('22-11-2026,Meera,Present,1');
      expect(lines).toContain('22-11-2026,Meera,Overtime,1');
      expect(lines).toContain('22-11-2026,Meera,Tips & Service Share,110');
      expect(lines).toContain('22-11-2026,Ravi,Absent,1');
      expect(lines).toContain('22-11-2026,Lena,Leave with Pay,1');
    });

    it('zoho: one row per employee', async () => {
      const { svc } = await fixed();
      const f = await svc.export(auth, { ...Q, format: 'zoho' }, NOW);
      expect(f.filename).toBe('payroll-2026-11-16-to-2026-11-22-zoho.csv');
      const lines = (f.body as string).trim().split('\r\n');
      expect(lines[0]).toBe('Employee ID,Employee Name,Present Days,Absent Days,Paid Leave Days,Unpaid Leave Days,Overtime Hours,Tips & Service Share');
      expect(lines).toHaveLength(5);
      expect(lines.find((l) => l.includes(',Meera,'))).toBe('s-meera,Meera,1,0,0,0,1,110');
    });
  });
});

describe('shortDate', () => {
  it('formats 2026-11-14 as "14 Nov"', () => {
    expect(shortDate('2026-11-14')).toBe('14 Nov');
    expect(shortDate('2026-01-05')).toBe('5 Jan');
  });
});
