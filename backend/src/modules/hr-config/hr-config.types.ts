/** Per-outlet staff & HR configuration (docs/phase-8/PLAN.md 2.2). */

export interface HrRole {
  key: string;
  name: string;
  /** Tip-split weight (hours x points). */
  points: number;
  /** Clash threshold: leave that would leave fewer than this many of the role on a day warns the manager. */
  minPerDay: number;
}

export interface LeaveType {
  key: string;
  name: string;
  perYear: number;
  paid: boolean;
}

export const TIP_METHODS = ['HOURS_X_POINTS', 'EQUAL', 'HOURS'] as const;
export type TipMethodKey = (typeof TIP_METHODS)[number];

export interface HrConfigValue {
  roles: HrRole[];
  leaveTypes: LeaveType[];
  /** 1 to 12; 1 = January. */
  leaveYearStartMonth: number;
  /** Monday, fixed. */
  weekStartsOn: 1;
  /** After this many minutes a clock-in is "Late N min". */
  lateGraceMinutes: number;
  /** No clock-in by start + this many minutes: Absent (alert). */
  absentAfterMinutes: number;
  dailyOvertimeAfterHours: number;
  weeklyOvertimeAfterHours: number;
  tips: { method: TipMethodKey; houseSharePercentOfService: number; includeCashTips: boolean };
  publishViaWhatsapp: boolean;
}

export const DEFAULT_HR_CONFIG: HrConfigValue = {
  roles: [
    { key: 'bartender', name: 'Bartender', points: 1.2, minPerDay: 2 },
    { key: 'captain', name: 'Captain', points: 1.3, minPerDay: 1 },
    { key: 'chef', name: 'Chef', points: 1.2, minPerDay: 1 },
    { key: 'cashier', name: 'Cashier', points: 1.0, minPerDay: 1 },
    { key: 'manager', name: 'Manager', points: 1.0, minPerDay: 1 },
    { key: 'waiter', name: 'Waiter', points: 1.0, minPerDay: 2 },
  ],
  leaveTypes: [
    { key: 'casual', name: 'Casual', perYear: 8, paid: true },
    { key: 'sick', name: 'Sick', perYear: 6, paid: true },
    { key: 'earned', name: 'Earned', perYear: 12, paid: true },
  ],
  leaveYearStartMonth: 1,
  weekStartsOn: 1,
  lateGraceMinutes: 5,
  absentAfterMinutes: 15,
  dailyOvertimeAfterHours: 9,
  weeklyOvertimeAfterHours: 48,
  tips: { method: 'HOURS_X_POINTS', houseSharePercentOfService: 20, includeCashTips: true },
  publishViaWhatsapp: true,
};

/**
 * Merges a stored JSON blob over the defaults so older rows get default values for new keys. Junk (wrong types)
 * falls back to the default for that key; an empty or malformed list falls back to the default list. The result
 * never shares objects with the defaults.
 */
export function hrWithDefaults(raw: unknown): HrConfigValue {
  const obj = (v: unknown) => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, any>) : {});
  const r = obj(raw);
  const d = DEFAULT_HR_CONFIG;
  const num = (v: unknown, dflt: number) => (typeof v === 'number' && Number.isFinite(v) ? v : dflt);
  const bool = (v: unknown, dflt: boolean) => (typeof v === 'boolean' ? v : dflt);

  const roles = Array.isArray(r.roles)
    ? (r.roles as unknown[])
        .map((x) => obj(x))
        .filter((x) => typeof x.key === 'string' && x.key && typeof x.name === 'string')
        .map((x) => ({ key: x.key as string, name: x.name as string, points: num(x.points, 1), minPerDay: num(x.minPerDay, 0) }))
    : [];
  const leaveTypes = Array.isArray(r.leaveTypes)
    ? (r.leaveTypes as unknown[])
        .map((x) => obj(x))
        .filter((x) => typeof x.key === 'string' && x.key && typeof x.name === 'string')
        .map((x) => ({ key: x.key as string, name: x.name as string, perYear: num(x.perYear, 0), paid: bool(x.paid, true) }))
    : [];
  const tips = obj(r.tips);
  return {
    roles: roles.length > 0 ? roles : d.roles.map((x) => ({ ...x })),
    leaveTypes: leaveTypes.length > 0 ? leaveTypes : d.leaveTypes.map((x) => ({ ...x })),
    leaveYearStartMonth: num(r.leaveYearStartMonth, d.leaveYearStartMonth),
    weekStartsOn: 1,
    lateGraceMinutes: num(r.lateGraceMinutes, d.lateGraceMinutes),
    absentAfterMinutes: num(r.absentAfterMinutes, d.absentAfterMinutes),
    dailyOvertimeAfterHours: num(r.dailyOvertimeAfterHours, d.dailyOvertimeAfterHours),
    weeklyOvertimeAfterHours: num(r.weeklyOvertimeAfterHours, d.weeklyOvertimeAfterHours),
    tips: {
      method: (TIP_METHODS as readonly string[]).includes(tips.method) ? (tips.method as TipMethodKey) : d.tips.method,
      houseSharePercentOfService: num(tips.houseSharePercentOfService, d.tips.houseSharePercentOfService),
      includeCashTips: bool(tips.includeCashTips, d.tips.includeCashTips),
    },
    publishViaWhatsapp: bool(r.publishViaWhatsapp, d.publishViaWhatsapp),
  };
}
