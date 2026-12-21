/** Pure helpers: message variables and date/time labels for bookings. No I/O. */
import { guestAppLink } from '../../common/helpers/app-links';

const dateFormatters = new Map<string, Intl.DateTimeFormat>();
const timeFormatters = new Map<string, Intl.DateTimeFormat>();

/** "Sat, 5 Dec" in the outlet's time zone. */
export function dateLabel(at: Date, tz: string): string {
  let f = dateFormatters.get(tz);
  if (!f) {
    f = new Intl.DateTimeFormat('en-IN', { timeZone: tz, weekday: 'short', day: 'numeric', month: 'short' });
    dateFormatters.set(tz, f);
  }
  return f.format(at);
}

/** "21:30" (24 h) in the outlet's time zone. */
export function timeLabel(at: Date, tz: string): string {
  let f = timeFormatters.get(tz);
  if (!f) {
    f = new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
    timeFormatters.set(tz, f);
  }
  return f.format(at);
}

/** `${GUEST_APP_BASE_URL}/#/book/s/{publicToken}` (PLAN 2.6; hash link since QA B-2). */
export function reservationStatusUrl(publicToken: string): string {
  return guestAppLink(`/book/s/${publicToken}`);
}

export interface VarsSource {
  guestName: string;
  partySize: number;
  startAt: Date;
  publicToken: string;
  depositStatus: string;
  depositAmount: { toString(): string } | null;
}

/** Template variables `{name} {date} {time} {party} {outlet} {deposit} {statusUrl}`. */
export function reservationVars(r: VarsSource, outletName: string, tz: string): Record<string, string> {
  const amount = r.depositAmount ? Number(r.depositAmount.toString()) : 0;
  const showDeposit = amount > 0 && (r.depositStatus === 'PAID' || r.depositStatus === 'REQUIRED');
  return {
    name: r.guestName,
    date: dateLabel(r.startAt, tz),
    time: timeLabel(r.startAt, tz),
    party: String(r.partySize),
    outlet: outletName,
    deposit: showDeposit ? `₹${amount.toLocaleString('en-IN')}` : '',
    statusUrl: reservationStatusUrl(r.publicToken),
  };
}
