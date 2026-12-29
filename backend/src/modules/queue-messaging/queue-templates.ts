import { QueueMessageKind } from '@prisma/client';

export type TemplateLocale = 'en' | 'ta' | 'hi';

/**
 * Message copy (PLAN 2.5). Variables: {token} {name} {position} {eta} {outlet} {grace} {statusUrl}; bookings add {date} {time} {party} {deposit}.
 * TODO(i18n): ta / hi are English copies until the translations arrive (Phase 6 RES_* entries too).
 */
const EN: Record<QueueMessageKind, string> = {
  TOKEN_CREATED:
    'Hi {name}, your token at {outlet} is {token}. Position {position}, about {eta} min wait. Track it here: {statusUrl}',
  CALLED:
    '{name}, your table is ready at {outlet}! Token {token}. Please come to the host desk within {grace} min.',
  GRACE_EXTENDED: "Okay {name}, we'll hold your table for 5 more minutes. Token {token}.",
  GRACE_REFUSED: 'We can only hold your table a little longer, please come to the desk. Token {token}.',
  NO_SHOW: "Token {token} at {outlet} was released because we couldn't reach you. Please see the host to rejoin.",
  CANCELLED: 'Your token {token} at {outlet} is cancelled. Please see the host if you want to rejoin.',
  STATUS: 'Token {token}: position {position}, about {eta} min. Track it here: {statusUrl}',
  HELP: "Reply STATUS for your position, 5 MIN if you're running late once your table is called, or CANCEL to leave the queue.",
  // Reservations (Phase 6 PLAN 2.6). Variables: {name} {date} {time} {party} {outlet} {deposit} {statusUrl}.
  RES_CONFIRMED: 'Hi {name}, your table for {party} at {outlet} is booked for {date}, {time}. Details: {statusUrl}',
  RES_REMINDER: 'Reminder: your table for {party} at {outlet} is today at {time}. Reply CONFIRM to confirm or CANCEL to cancel. Details: {statusUrl}',
  RES_CANCELLED: 'Your booking at {outlet} for {date}, {time} is cancelled. We hope to see you another time.',
  RES_NO_SHOW: "We held your table at {outlet} for {time} but couldn't reach you, so the booking was released.",
  RES_CONFIRM_ACK: 'Thanks {name}, your booking at {outlet} for {date}, {time} is confirmed.',
  // Phase 8 H-B: the staff member's published week (plain session text, never an approved template).
  // Variables: {name} {outlet} {week} {shifts}; {shifts} is one "Mon 16 Nov 16:00-00:00 Main bar" per line.
  STAFF_ROSTER: 'Hi {name}, your roster at {outlet} for the week of {week} is published:\n{shifts}\nOpen My shifts in the app to swap a shift or request leave.',
  // Phase 10 N-E: own online ordering (plain session text, never an approved template). ONLINE_OTP variables:
  // {outlet} {code}. ONLINE_UPDATE variables: {number} {outlet} {message} {statusUrl}; {message} is one plain sentence
  // per event, composed by modules/online/notifier/online-messages.ts.
  ONLINE_OTP: 'Your {outlet} ordering code is {code}. It is valid for 5 minutes. Please do not share it with anyone.',
  ONLINE_UPDATE: 'Order {number} at {outlet}: {message} Track your order: {statusUrl}',
  // Bill sharing (Dec 2026). Variables: {outlet} {number} {amount} {billUrl}; no guest name, the number may be anyone's.
  BILL_SHARED: 'Thank you for visiting {outlet}. Your bill {number} for {amount} is here: {billUrl} . Please keep this link for your records.',
};

export const QUEUE_TEMPLATES: Record<TemplateLocale, Record<QueueMessageKind, string>> = {
  en: EN,
  ta: EN, // TODO: Tamil
  hi: EN, // TODO: Hindi
};

/** Kinds sent as approved WhatsApp templates (outside the 24 h session window). */
export const TEMPLATE_KINDS: ReadonlySet<QueueMessageKind> = new Set<QueueMessageKind>([
  'TOKEN_CREATED',
  'CALLED',
  'NO_SHOW',
  // Phase 6: booking confirmation and reminder go out as approved templates too (the guest may not have written
  // to us in the last 24 h). Cancel, no-show and ack are replies or follow-ups sent as plain text.
  'RES_CONFIRMED',
  'RES_REMINDER',
  // A guest who asks for the bill has usually never written to us, so it can only go out as a template.
  'BILL_SHARED',
]);

/** Order of the body parameters ({{1}}, {{2}}, ...) of each approved Meta template. */
export const TEMPLATE_PARAMS: Partial<Record<QueueMessageKind, string[]>> = {
  TOKEN_CREATED: ['name', 'token', 'position', 'eta', 'outlet'],
  CALLED: ['name', 'token', 'outlet', 'grace'],
  NO_SHOW: ['token', 'outlet'],
  // Phase 6. WHATSAPP_TPL_RES_CONFIRMED: {{1}} name, {{2}} party, {{3}} outlet, {{4}} date, {{5}} time, {{6}} statusUrl
  RES_CONFIRMED: ['name', 'party', 'outlet', 'date', 'time', 'statusUrl'],
  // WHATSAPP_TPL_RES_REMINDER: {{1}} party, {{2}} outlet, {{3}} time
  RES_REMINDER: ['party', 'outlet', 'time'],
  BILL_SHARED: ['outlet', 'number', 'amount', 'billUrl'],
  // Optional templates (Dec 2026): used when the name is set, otherwise plain text, which Meta only delivers when
  // the guest wrote to us in the last 24 h. ONLINE_OTP is Meta's authentication template: its one value is the code.
  RES_CANCELLED: ['outlet', 'date', 'time'],
  RES_NO_SHOW: ['outlet', 'time'],
  ONLINE_OTP: ['code'],
  ONLINE_UPDATE: ['number', 'outlet', 'message', 'statusUrl'],
};

/**
 * Makes a value safe as a template parameter: Meta refuses line breaks, tabs, runs of spaces and empty values.
 * Example: templateParam('Priya\n  R') === 'Priya R'; templateParam('') === '-'.
 */
export function templateParam(value: string | undefined): string {
  return (value ?? '').replace(/\s+/g, ' ').trim() || '-';
}

export function asLocale(locale: string | undefined): TemplateLocale {
  return locale === 'ta' || locale === 'hi' ? locale : 'en';
}

export function renderTemplate(kind: QueueMessageKind, locale: string, vars: Record<string, string>): string {
  const text = QUEUE_TEMPLATES[asLocale(locale)][kind];
  return text.replace(/\{(\w+)\}/g, (_m, k: string) => vars[k] ?? '');
}

/** "+919876543210" to "+91*******10". Used wherever a number reaches a log line. */
export function maskPhone(e164: string | null | undefined): string {
  if (!e164) return '(none)';
  if (e164.length <= 5) return '*'.repeat(e164.length);
  return `${e164.slice(0, 3)}${'*'.repeat(e164.length - 5)}${e164.slice(-2)}`;
}
