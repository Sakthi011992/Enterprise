import { Prisma } from '@prisma/client';
import { toDateOnly } from '../../common/pricing/business-date';
import { DEFAULT_HR_CONFIG, HrConfigValue } from '../hr-config/hr-config.types';
import { addDays } from '../reservations/reservation-time';
import { shiftInstants } from './hr-math';
import { LeaveService } from './leave/leave.service';
import { MeService } from './me/me.service';
import { RosterService } from './roster/roster.service';
import { ShiftViewService } from './roster/shift-view.service';
import { CatalogService } from './staff/catalog.service';
import { StaffService } from './staff/staff.service';
import { SwapsService } from './swaps/swaps.service';

/**
 * In-memory world and fake repositories for the Phase 8 H-B specs. The fakes implement exactly the repository
 * methods the services call, over plain arrays; `tx` arguments are ignored.
 */

export const TZ = 'Asia/Kolkata';
/** Tuesday 17 Nov 2026, 11:30 IST. The roster week is 16-22 Nov 2026 (Monday 16 Nov). */
export const NOW = new Date('2026-11-17T06:00:00.000Z');
export const WEEK = '2026-11-16';
export const D = (n: number | string) => new Prisma.Decimal(n);

export const grant = (level: string) => ({ level: level as any, limit: null });
export const auth: any = {
  userId: 'u-lena',
  username: 'lena',
  tenantId: 't1',
  outletId: 'o1',
  personaId: 'p-hr',
  personaKey: 'hr',
  permissions: { 'hr.roster': grant('EDIT'), 'hr.leave': grant('EDIT'), 'hr.attendance': grant('EDIT') },
  role: 'USER',
};
export const viewOnly: any = { ...auth, permissions: { 'hr.roster': grant('VIEW') } };
export const authOf = (userId: string): any => ({ ...auth, userId, permissions: {} });

export const codeOf = async (p: Promise<unknown>): Promise<string | undefined> => {
  try {
    await p;
  } catch (e: any) {
    return e?.getResponse?.().code ?? e?.response?.code ?? `ERR:${e?.message}`;
  }
  return undefined;
};
export const detailsOf = async (p: Promise<unknown>): Promise<any> => {
  try {
    await p;
  } catch (e: any) {
    return e?.getResponse?.().details;
  }
  return undefined;
};

export interface Person {
  key: string;
  name: string;
  roleKey: string;
  phone?: string | null;
  consent?: boolean;
  cost?: number | null;
  active?: boolean;
  maxWeeklyHours?: number;
}

export const PEOPLE: Person[] = [
  { key: 'meera', name: 'Meera', roleKey: 'bartender', phone: '+919876500201', consent: true, cost: 260 },
  { key: 'sam', name: 'Sam', roleKey: 'bartender', phone: '+919876500207', consent: true, cost: 240 },
  { key: 'arun', name: 'Arun', roleKey: 'captain', phone: '+919876500202', consent: true, cost: 300 },
  { key: 'priya', name: 'Priya', roleKey: 'manager', phone: '+919876500203', consent: true, cost: 250 },
  { key: 'daniel', name: 'Daniel', roleKey: 'chef', phone: '+919876500204', consent: false, cost: 220 },
  { key: 'ravi', name: 'Ravi', roleKey: 'cashier', phone: '+919876500205', consent: true, cost: 180 },
  { key: 'lena', name: 'Lena', roleKey: 'cashier', phone: '+919876500206', consent: true, cost: null },
];

let seq = 0;
const nextId = (p: string) => `${p}-${++seq}`;

export class World {
  config: HrConfigValue = JSON.parse(JSON.stringify(DEFAULT_HR_CONFIG));
  whatsappEnabled = true;
  users: any[] = [];
  profiles: any[] = [];
  stations: any[] = [];
  templates: any[] = [];
  shifts: any[] = [];
  leaves: any[] = [];
  balances: any[] = [];
  swaps: any[] = [];
  notifications: any[] = [];
  audits: any[] = [];
  messages: any[] = [];
  events: any[] = [];
  tipPools: any[] = [];
  orders: any[] = [];

  constructor(people: Person[] = PEOPLE) {
    this.stations = [
      { id: 'st-main', tenantId: 't1', outletId: 'o1', name: 'Main bar', active: true },
      { id: 'st-roof', tenantId: 't1', outletId: 'o1', name: 'Rooftop bar', active: true },
    ];
    this.templates = [
      { id: 'tp-eve', tenantId: 't1', outletId: 'o1', name: 'Evening', startTime: '16:00', endTime: '00:00', breakMinutes: 30, color: 'accent', active: true },
      { id: 'tp-late', tenantId: 't1', outletId: 'o1', name: 'Late', startTime: '19:00', endTime: '02:00', breakMinutes: 30, color: 'info', active: true },
    ];
    for (const p of people) {
      this.users.push({
        id: `u-${p.key}`,
        username: p.key,
        displayName: p.name,
        phone: p.phone === undefined ? null : p.phone,
        isActive: true,
        deletedAt: null,
      });
      this.profiles.push({
        id: `s-${p.key}`,
        tenantId: 't1',
        outletId: 'o1',
        userId: `u-${p.key}`,
        roleKey: p.roleKey,
        designation: null,
        defaultStationId: null,
        hourlyCost: p.cost === null || p.cost === undefined ? null : D(p.cost),
        maxWeeklyHours: p.maxWeeklyHours ?? 48,
        joinedOn: null,
        whatsappConsent: p.consent ?? false,
        active: p.active ?? true,
        createdAt: new Date('2026-01-01T00:00:00Z'),
        updatedAt: new Date('2026-01-01T00:00:00Z'),
      });
    }
  }

  /** Adds a shift on `date` with outlet-local times (end <= start means the next day). */
  addShift(staffKey: string, date: string, start = '16:00', end = '00:00', over: any = {}) {
    const { startAt, endAt } = shiftInstants(date, start, end, TZ);
    const row = {
      id: over.id ?? nextId('sh'),
      tenantId: 't1',
      outletId: 'o1',
      staffId: `s-${staffKey}`,
      date: toDateOnly(date),
      startAt,
      endAt,
      templateId: null,
      stationId: null,
      breakMinutes: 30,
      note: null,
      status: 'PUBLISHED',
      publishedAt: null,
      createdById: null,
      createdAt: new Date(),
      updatedAt: new Date(),
      ...over,
    };
    this.shifts.push(row);
    return row;
  }

  addLeave(staffKey: string, from: string, to: string, over: any = {}) {
    const days = over.days ?? (Date.parse(to) - Date.parse(from)) / 86_400_000 + 1;
    const row = {
      id: over.id ?? nextId('lv'),
      tenantId: 't1',
      outletId: 'o1',
      staffId: `s-${staffKey}`,
      typeKey: 'casual',
      fromDate: toDateOnly(from),
      toDate: toDateOnly(to),
      days: D(days),
      reason: null,
      status: 'PENDING',
      decidedById: null,
      decidedAt: null,
      createdAt: new Date('2026-11-10T00:00:00Z'),
      ...over,
    };
    this.leaves.push(row);
    return row;
  }

  addBalance(staffKey: string, typeKey: string, entitled: number, adjusted = 0, year = 2026) {
    this.balances.push({ id: nextId('lb'), tenantId: 't1', staffId: `s-${staffKey}`, typeKey, year, entitled: D(entitled), adjusted: D(adjusted) });
  }

  addOrder(paidAtIso: string, subtotal: number, discount = 0) {
    this.orders.push({ paidAt: new Date(paidAtIso), subtotal: D(subtotal), discountTotal: D(discount) });
  }

  get live() {
    return this.shifts.filter((s) => s.status !== 'CANCELLED');
  }
}

const iso = (d: Date) => d.toISOString().slice(0, 10);
const inRange = (d: Date, from: string, to: string) => iso(d) >= from && iso(d) <= to;
const by = <T>(rows: T[], f: (a: T, b: T) => number) => [...rows].sort(f);

export function fakes(w: World) {
  const support: any = {
    transaction: async (fn: any) => fn({}),
    findOutlet: async () => ({ id: 'o1', tenantId: 't1', name: 'Pegs & Bottles', timezone: TZ }),
    users: async (ids: string[]) => w.users.filter((u) => ids.includes(u.id)),
    userInOutlet: async (userId: string) => (w.users.some((u) => u.id === userId) ? { userId } : null),
    createNotification: async (_tx: any, data: any) => {
      w.notifications.push(data);
      return data;
    },
    createAudit: async (_tx: any, data: any) => {
      w.audits.push(data);
      return data;
    },
  };

  const staffRepo: any = {
    profilesByOutlet: async (outletId: string, includeInactive: boolean) =>
      w.profiles.filter((p) => p.outletId === outletId && (includeInactive || p.active)),
    findProfile: async (id: string, outletId: string) => w.profiles.find((p) => p.id === id && p.outletId === outletId) ?? null,
    findProfileByUser: async (userId: string, outletId: string) => w.profiles.find((p) => p.userId === userId && p.outletId === outletId) ?? null,
    profilesByIds: async (ids: string[]) => w.profiles.filter((p) => ids.includes(p.id)),
    createProfile: async (data: any) => {
      const row = { id: nextId('s'), createdAt: new Date(), updatedAt: new Date(), ...data };
      w.profiles.push(row);
      return row;
    },
    updateProfile: async (id: string, data: any) => Object.assign(w.profiles.find((p) => p.id === id), data),
    listStations: async () => w.stations,
    findStation: async (id: string, outletId: string) => w.stations.find((s) => s.id === id && s.outletId === outletId) ?? null,
    findStationByName: async (outletId: string, name: string) => w.stations.find((s) => s.outletId === outletId && s.name === name) ?? null,
    stationsByIds: async (ids: string[]) => w.stations.filter((s) => ids.includes(s.id)),
    createStation: async (data: any) => {
      const row = { id: nextId('st'), active: true, ...data };
      w.stations.push(row);
      return row;
    },
    updateStation: async (id: string, data: any) => Object.assign(w.stations.find((s) => s.id === id), data),
    listTemplates: async () => w.templates,
    findTemplate: async (id: string, outletId: string) => w.templates.find((t) => t.id === id && t.outletId === outletId) ?? null,
    findTemplateByName: async (outletId: string, name: string) => w.templates.find((t) => t.outletId === outletId && t.name === name) ?? null,
    templatesByIds: async (ids: string[]) => w.templates.filter((t) => ids.includes(t.id)),
    createTemplate: async (data: any) => {
      const row = { id: nextId('tp'), active: true, ...data };
      w.templates.push(row);
      return row;
    },
    updateTemplate: async (id: string, data: any) => Object.assign(w.templates.find((t) => t.id === id), data),
  };

  const rosterRepo: any = {
    findShift: async (id: string, outletId: string) => w.shifts.find((s) => s.id === id && s.outletId === outletId) ?? null,
    shiftsByIds: async (ids: string[]) => w.shifts.filter((s) => ids.includes(s.id)),
    shiftsBetween: async (outletId: string, from: string, to: string) =>
      by(w.live.filter((s) => s.outletId === outletId && inRange(s.date, from, to)), (a, b) => a.startAt - b.startAt),
    staffShiftsBetween: async (staffId: string, from: string, to: string) =>
      by(w.live.filter((s) => s.staffId === staffId && inRange(s.date, from, to)), (a, b) => a.startAt - b.startAt),
    overlapping: async (staffId: string, startAt: Date, endAt: Date, excludeId?: string) =>
      w.live.find((s) => s.staffId === staffId && s.id !== excludeId && s.startAt < endAt && s.endAt > startAt) ?? null,
    draftsBetween: async (outletId: string, from: string, to: string) =>
      w.shifts.filter((s) => s.outletId === outletId && s.status === 'DRAFT' && inRange(s.date, from, to)),
    createShift: async (_tx: any, data: any) => {
      const row = { id: nextId('sh'), publishedAt: null, createdAt: new Date(), updatedAt: new Date(), ...data };
      w.shifts.push(row);
      return row;
    },
    createShifts: async (_tx: any, rows: any[]) => {
      for (const data of rows) w.shifts.push({ id: nextId('sh'), publishedAt: null, createdAt: new Date(), updatedAt: new Date(), ...data });
      return rows.length;
    },
    updateShift: async (_tx: any, id: string, data: any) => Object.assign(w.shifts.find((s) => s.id === id), data),
    cancelShifts: async (_tx: any, ids: string[]) => {
      w.shifts.filter((s) => ids.includes(s.id)).forEach((s) => (s.status = 'CANCELLED'));
      return { count: ids.length };
    },
    publishShifts: async (_tx: any, ids: string[], at: Date) => {
      w.shifts.filter((s) => ids.includes(s.id)).forEach((s) => Object.assign(s, { status: 'PUBLISHED', publishedAt: at }));
      return { count: ids.length };
    },
    paidOrdersBetween: async (_outletId: string, from: Date, to: Date) => w.orders.filter((o) => o.paidAt >= from && o.paidAt < to),
  };

  const leaveRepo: any = {
    find: async (id: string, outletId: string) => w.leaves.find((l) => l.id === id && l.outletId === outletId) ?? null,
    list: async (outletId: string, q: any) =>
      w.leaves.filter(
        (l) =>
          l.outletId === outletId &&
          (!q.statuses?.length || q.statuses.includes(l.status)) &&
          (!q.staffId || l.staffId === q.staffId) &&
          (!q.from || iso(l.toDate) >= q.from) &&
          (!q.to || iso(l.fromDate) <= q.to),
      ),
    approvedBetween: async (outletId: string, from: string, to: string) =>
      w.leaves.filter((l) => l.outletId === outletId && l.status === 'APPROVED' && iso(l.fromDate) <= to && iso(l.toDate) >= from),
    activeForStaff: async (staffId: string, from: string, to: string) =>
      w.leaves.filter((l) => l.staffId === staffId && ['PENDING', 'APPROVED'].includes(l.status) && iso(l.fromDate) <= to && iso(l.toDate) >= from),
    forStaffStartingBetween: async (staffIds: string[], statuses: string[], from: string, to: string) =>
      w.leaves.filter((l) => staffIds.includes(l.staffId) && statuses.includes(l.status) && iso(l.fromDate) >= from && iso(l.fromDate) <= to),
    create: async (_tx: any, data: any) => {
      const row = { id: nextId('lv'), decidedById: null, decidedAt: null, createdAt: new Date(), ...data };
      w.leaves.push(row);
      return row;
    },
    update: async (_tx: any, id: string, data: any) => Object.assign(w.leaves.find((l) => l.id === id), data),
    balances: async (staffIds: string[], year: number) => w.balances.filter((b) => staffIds.includes(b.staffId) && b.year === year),
    findBalance: async (staffId: string, typeKey: string, year: number) =>
      w.balances.find((b) => b.staffId === staffId && b.typeKey === typeKey && b.year === year) ?? null,
    upsertBalance: async (_tx: any, data: any) => {
      const row = w.balances.find((b) => b.staffId === data.staffId && b.typeKey === data.typeKey && b.year === data.year);
      if (row) row.adjusted = data.adjusted;
      else w.balances.push({ id: nextId('lb'), ...data });
    },
  };

  const swapsRepo: any = {
    find: async (id: string, outletId: string) => w.swaps.find((s) => s.id === id && s.outletId === outletId) ?? null,
    list: async (outletId: string, statuses: string[]) => w.swaps.filter((s) => s.outletId === outletId && statuses.includes(s.status)),
    forStaff: async (staffId: string, statuses: string[]) =>
      w.swaps.filter((s) => statuses.includes(s.status) && (s.fromStaffId === staffId || s.toStaffId === staffId)),
    openForShift: async (shiftId: string) => w.swaps.find((s) => s.shiftId === shiftId && ['OFFERED', 'ACCEPTED'].includes(s.status)) ?? null,
    create: async (_tx: any, data: any) => {
      const row = { id: nextId('sw'), createdAt: new Date(), updatedAt: new Date(), decidedById: null, ...data };
      w.swaps.push(row);
      return row;
    },
    update: async (_tx: any, id: string, data: any) => Object.assign(w.swaps.find((s) => s.id === id), data),
    cancelOpenForShifts: async (_tx: any, shiftIds: string[], exceptId?: string) => {
      w.swaps
        .filter((s) => shiftIds.includes(s.shiftId) && ['OFFERED', 'ACCEPTED'].includes(s.status) && s.id !== exceptId)
        .forEach((s) => (s.status = 'CANCELLED'));
      return { count: 0 };
    },
  };

  const meRepo: any = {
    attendanceEvents: async (staffId: string, from: Date, to: Date) => w.events.filter((e) => e.staffId === staffId && e.at >= from && e.at <= to),
    tipLine: async (_outletId: string, weekStart: string, staffId: string) => {
      const pool = w.tipPools.find((p) => iso(p.weekStart) === weekStart && ['DRAFT', 'LOCKED'].includes(p.status));
      return pool?.lines.find((l: any) => l.staffId === staffId) ?? null;
    },
  };

  const config: any = { get: jest.fn(async () => w.config) };
  const messaging: any = {
    enqueueStaff: jest.fn(async (_tx: any, input: any) => {
      if (!w.whatsappEnabled) return false;
      w.messages.push({ kind: 'STAFF_ROSTER', entryId: null, reservationId: null, ...input });
      return true;
    }),
  };
  return { support, staffRepo, rosterRepo, leaveRepo, swapsRepo, meRepo, config, messaging };
}

/** Wires every H-B service over the fakes. */
export function build(w: World = new World()) {
  const f = fakes(w);
  const staff = new StaffService(f.staffRepo, f.support, f.config);
  const views = new ShiftViewService(staff, f.staffRepo, f.support);
  const roster = new RosterService(f.rosterRepo, f.staffRepo, staff, f.leaveRepo, f.swapsRepo, f.support, f.config, f.messaging, views);
  const leave = new LeaveService(f.leaveRepo, f.rosterRepo, f.staffRepo, staff, f.swapsRepo, f.support, f.config, views);
  const swaps = new SwapsService(f.swapsRepo, f.rosterRepo, roster, f.staffRepo, staff, f.support, views);
  const me = new MeService(f.meRepo, f.rosterRepo, f.staffRepo, staff, leave, swaps, views, f.config);
  const catalog = new CatalogService(f.staffRepo);
  return { w, ...f, staff, views, roster, leave, swaps, me, catalog };
}

/** Jest fake clock pinned to NOW (timers other than Date are left alone). */
export function pinClock(now: Date = NOW): void {
  beforeAll(() => {
    jest.useFakeTimers({
      now,
      doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
    });
  });
  afterAll(() => jest.useRealTimers());
}

export { addDays };
