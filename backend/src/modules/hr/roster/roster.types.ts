import { ShiftStatus } from '@prisma/client';

export interface ShiftView {
  id: string;
  staff: { id: string; userId: string; name: string; roleKey: string; designation: string | null };
  /** Outlet-local day the shift belongs to ("YYYY-MM-DD"). Overnight shifts belong to their start date. */
  date: string;
  startAt: string;
  endAt: string;
  /** Outlet-local "HH:MM". */
  startTime: string;
  endTime: string;
  overnight: boolean;
  template: { id: string; name: string } | null;
  station: { id: string; name: string } | null;
  breakMinutes: number;
  note: string | null;
  status: ShiftStatus;
  /** Scheduled minutes minus the break. */
  minutes: number;
}

export interface RosterStaffRow {
  id: string;
  userId: string;
  name: string;
  roleKey: string;
  designation: string | null;
  active: boolean;
  maxWeeklyHours: number;
  shifts: ShiftView[];
  /** Scheduled minutes for the week, breaks excluded. */
  minutes: number;
  /** Hours above the staff member's weekly limit (0 when within). */
  overHours: number;
}

export interface RosterWeek {
  weekStart: string;
  staff: RosterStaffRow[];
  days: { date: string; forecastSales: number | null; scheduledCost: number }[];
  labourCostPercent: number | null;
  uncostedStaff: number;
  /** At least one non-cancelled shift of the week has been published. */
  published: boolean;
  /** At least one non-cancelled shift of the week is still a draft (new, or changed after publishing). */
  hasDraftChanges: boolean;
}
