/** Per-outlet reservation configuration (docs/phase-6/PLAN.md 2.2). One row per outlet. */

export type WeekDay = 0 | 1 | 2 | 3 | 4 | 5 | 6;
export const WEEK_DAYS: readonly WeekDay[] = [0, 1, 2, 3, 4, 5, 6];
export const SLOT_MINUTES = [15, 30, 60] as const;
export type SlotMinutes = (typeof SLOT_MINUTES)[number];

export interface OpeningHours {
  /** 0 = Sunday ... 6 = Saturday (the day the booking day starts on). */
  day: WeekDay;
  /** "HH:MM". */
  open: string;
  /** "HH:MM". A close earlier than the open means after midnight, still the opening day. */
  close: string;
}

export interface ReservationConfigValue {
  enabled: boolean;
  onlineBooking: boolean;
  slotMinutes: SlotMinutes;
  durationMinutes: number;
  holdMinutes: number;
  /** 0 = off; otherwise at least holdMinutes. */
  autoNoShowAfterMinutes: number;
  reserveTableBeforeMinutes: number;
  protectForWalkInMinutes: number;
  openingHours: OpeningHours[];
  lastBookingBeforeCloseMinutes: number;
  maxPartyOnline: number;
  maxDaysAhead: number;
  /** 0 = never. */
  depositFromParty: number;
  depositPerPerson: number;
  /** 0 = off. */
  reminderHoursBefore: number;
  freeCancelHoursBefore: number;
}

export const DEFAULT_RESERVATION_CONFIG: ReservationConfigValue = {
  enabled: true,
  onlineBooking: false,
  slotMinutes: 30,
  durationMinutes: 120,
  holdMinutes: 15,
  autoNoShowAfterMinutes: 30,
  reserveTableBeforeMinutes: 30,
  protectForWalkInMinutes: 60,
  openingHours: WEEK_DAYS.map((day) => ({ day, open: '18:00', close: '01:00' })),
  lastBookingBeforeCloseMinutes: 60,
  maxPartyOnline: 10,
  maxDaysAhead: 30,
  depositFromParty: 6,
  depositPerPerson: 250,
  reminderHoursBefore: 3,
  freeCancelHoursBefore: 4,
};

/** Merges a stored JSON blob over the defaults, so missing keys (older rows) get default values. */
export function reservationWithDefaults(raw: unknown): ReservationConfigValue {
  const r = (raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {}) as Partial<ReservationConfigValue>;
  const d = DEFAULT_RESERVATION_CONFIG;
  return {
    ...d,
    ...r,
    openingHours: Array.isArray(r.openingHours)
      ? r.openingHours.map((h) => ({ ...h }))
      : d.openingHours.map((h) => ({ ...h })),
  };
}
