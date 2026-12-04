import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { AttendanceRepository } from '../attendance/attendance.repository';
import { AttendanceService } from '../attendance/attendance.service';
import { datesBetween, PayrollLeaveDay, PayrollRow, PayrollStaff, payrollRows, PayrollTip, PayrollWorkedDay } from '../hr-math';
import { TipsRepository } from '../tips/tips.repository';
import { buildPayrollFile, ExportFile } from './payroll-export';
import { PayrollExportQueryDto, PayrollQueryDto } from './payroll.dto';
import { PayrollRepository } from './payroll.repository';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_DAYS = 62;
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** "14 Nov". */
export const shortDate = (iso: string) => `${Number(iso.slice(8, 10))} ${MONTHS[Number(iso.slice(5, 7)) - 1]}`;

export interface PayrollBlocker {
  staffId: string;
  name: string;
  outletId: string;
  date: string;
  kind: 'MISSING_CLOCK_OUT';
}

export interface PayrollPreview {
  from: string;
  to: string;
  outletIds: string[];
  staffCount: number;
  hours: number;
  overtime: number;
  tipsAndService: number;
  rows: PayrollRow[];
  blockers: PayrollBlocker[];
}

/**
 * Payroll inputs for a period (PLAN 2.5, D-1, D-14): per staff member the days present, absent and on leave, worked
 * hours (breaks deducted), overtime and the tips and service share of the LOCKED pools whose week ends in the
 * period. No salary is computed. The export is refused while any clock-out is missing.
 */
@Injectable()
export class PayrollService {
  constructor(
    private repo: PayrollRepository,
    private attendance: AttendanceService,
    private attendanceRepo: AttendanceRepository,
    private tips: TipsRepository,
    private config: HrConfigService,
  ) {}

  async preview(auth: AuthUser, q: PayrollQueryDto, now: Date = new Date()): Promise<PayrollPreview> {
    if (!DATE_RE.test(q.from) || !DATE_RE.test(q.to) || q.from > q.to) throw apiError(400, 'RANGE_INVALID', 'from must be on or before to (YYYY-MM-DD)');
    if (datesBetween(q.from, q.to).length > MAX_DAYS) throw apiError(400, 'RANGE_TOO_LARGE', `At most ${MAX_DAYS} days`);

    const wanted = q.outletIds?.length ? [...new Set(q.outletIds)] : [auth.outletId];
    const outlets = await this.repo.userOutlets(auth.userId, wanted);
    if (outlets.length !== wanted.length) throw apiError(403, 'NO_OUTLET_ACCESS', 'You cannot export payroll for one of these outlets');

    const rows: PayrollRow[] = [];
    const blockers: PayrollBlocker[] = [];
    for (const outlet of outlets) {
      const cfg = await this.config.get(outlet.id);
      const days = await this.attendance.outletDays(outlet.id, outlet.timezone, q.from, q.to, now, cfg);
      const profiles = await this.attendanceRepo.profilesByOutlets([outlet.id]);
      const names = new Map(profiles.map((p) => [p.id, p.name]));

      const worked: PayrollWorkedDay[] = [];
      for (const d of days) {
        worked.push({ staffId: d.staffId, date: d.date, workedMinutes: d.worked.workedMinutes, overtimeMinutes: d.overtimeMinutes });
        if (d.worked.missingClockOut) blockers.push({ staffId: d.staffId, name: names.get(d.staffId) ?? '', outletId: outlet.id, date: d.date, kind: 'MISSING_CLOCK_OUT' });
      }
      // Rostered shifts that have already ended count as scheduled (a no-show is then an absent day).
      const scheduled = days.filter((d) => d.shift && d.shift.endAt.getTime() <= now.getTime()).map((d) => ({ staffId: d.staffId, date: d.date }));

      const leave: PayrollLeaveDay[] = [];
      for (const r of await this.attendanceRepo.approvedLeave([outlet.id], q.from, q.to)) {
        const paid = cfg.leaveTypes.find((t) => t.key === r.typeKey)?.paid ?? true;
        const single = r.fromDate === r.toDate;
        for (const date of datesBetween(r.fromDate < q.from ? q.from : r.fromDate, r.toDate > q.to ? q.to : r.toDate)) {
          leave.push({ staffId: r.staffId, date, days: single && r.days.lt(1) ? r.days : 1, paid });
        }
      }

      const tips: PayrollTip[] = [];
      for (const pool of await this.tips.lockedPoolsEndingBetween([outlet.id], q.from, q.to)) {
        for (const l of pool.lines) tips.push({ staffId: l.staffId, amount: l.amount.plus(l.adjustment) });
      }

      const hasData = new Set<string>([...worked.filter((w) => w.workedMinutes > 0).map((w) => w.staffId), ...leave.map((l) => l.staffId), ...tips.map((t) => t.staffId), ...scheduled.map((s) => s.staffId)]);
      const staff: PayrollStaff[] = profiles
        .filter((p) => p.active || hasData.has(p.id))
        .map((p) => ({ staffId: p.id, name: p.name, roleKey: p.roleKey, designation: p.designation, outlet: outlet.name }));

      rows.push(...payrollRows({ from: q.from, to: q.to, staff, worked, scheduled, leave, tips }));
    }
    rows.sort((a, b) => a.name.localeCompare(b.name) || a.staffId.localeCompare(b.staffId));
    blockers.sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.name.localeCompare(b.name)));

    const sum = (f: (r: PayrollRow) => number) => Math.round(rows.reduce((a, r) => a + f(r), 0) * 100) / 100;
    return {
      from: q.from,
      to: q.to,
      outletIds: outlets.map((o) => o.id),
      staffCount: rows.length,
      hours: sum((r) => r.hours),
      overtime: sum((r) => r.overtimeHours),
      tipsAndService: sum((r) => r.tipsAndService),
      rows,
      blockers,
    };
  }

  /** The download for `format`; `PAYROLL_BLOCKED` 409 (with the blockers) while clock-outs are missing. */
  async export(auth: AuthUser, q: PayrollExportQueryDto, now: Date = new Date()): Promise<ExportFile> {
    const p = await this.preview(auth, q, now);
    if (p.blockers.length) {
      const people = new Set(p.blockers.map((b) => b.staffId)).size;
      const list = p.blockers.map((b) => `${b.name} ${shortDate(b.date)}`).join(', ');
      throw apiError(409, 'PAYROLL_BLOCKED', `${people} staff ${people === 1 ? 'has' : 'have'} missing clock-outs (${list})`, { blockers: p.blockers });
    }
    return buildPayrollFile(q.format ?? 'xlsx', p.rows, q.from, q.to);
  }
}
