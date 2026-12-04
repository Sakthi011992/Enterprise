import { LeaveStatus } from '@prisma/client';
import { Clash } from '../hr-math';
import { ShiftView } from '../roster/roster.types';

export interface LeaveView {
  id: string;
  staff: { id: string; userId: string; name: string; roleKey: string };
  typeKey: string;
  typeName: string;
  fromDate: string;
  toDate: string;
  days: number;
  halfDay: boolean;
  reason: string | null;
  status: LeaveStatus;
  decidedAt: string | null;
  createdAt: string;
  /**
   * PENDING: the balance if this request is approved (available minus its days). APPROVED: the current balance
   * (already deducted). DECLINED and CANCELLED: null.
   */
  balanceAfter: number | null;
  /** PENDING only: the worst day where approving leaves the role under its minimum, else null. */
  clash: Clash | null;
  /** PENDING only: cover candidates for the requester's first rostered day in the request. */
  cover: { shiftId: string; date: string; candidates: { id: string; name: string }[] } | null;
}

export interface BalanceLine {
  typeKey: string;
  typeName: string;
  paid: boolean;
  entitled: number;
  adjusted: number;
  approved: number;
  pending: number;
  /** entitled + adjusted - approved */
  available: number;
  /** available - pending */
  afterPending: number;
}

export interface LeaveDecisionResult {
  request: LeaveView;
  /** Shifts cancelled because of the approval (so the UI can offer cover via GET /hr/cover?shiftId=). */
  cancelledShifts: ShiftView[];
}
