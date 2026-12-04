import { StaffProfile } from '@prisma/client';

/** A staff profile with its user's display name, username and phone (the phone is unmasked: server-side only). */
export type StaffRecord = StaffProfile & { name: string; username: string; phone: string | null };

export interface StaffView {
  id: string;
  userId: string;
  name: string;
  username: string;
  /** Masked, e.g. "+91*******01". */
  phone: string | null;
  roleKey: string;
  designation: string | null;
  defaultStationId: string | null;
  /** Only present for callers with hr.roster EDIT. */
  hourlyCost?: number | null;
  maxWeeklyHours: number;
  joinedOn: string | null;
  whatsappConsent: boolean;
  active: boolean;
}

export interface StationView {
  id: string;
  name: string;
  active: boolean;
}

export interface TemplateView {
  id: string;
  name: string;
  startTime: string;
  endTime: string;
  overnight: boolean;
  breakMinutes: number;
  color: string | null;
  active: boolean;
}
