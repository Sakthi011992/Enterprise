import { SwapStatus } from '@prisma/client';
import { ShiftView } from '../roster/roster.types';

export interface SwapView {
  id: string;
  status: SwapStatus;
  note: string | null;
  shift: ShiftView | null;
  from: { id: string; userId: string; name: string };
  to: { id: string; userId: string; name: string };
  /** Relative to the viewer in self-service: OUT = I offered it, IN = offered to me. Absent in the manager list. */
  direction?: 'OUT' | 'IN';
  createdAt: string;
  updatedAt: string;
}
