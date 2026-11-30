import { QueueMessageKind } from '@prisma/client';

export type TemplateLocale = 'en' | 'ta' | 'hi';

/**
 * Message copy (PLAN 2.5). Variables: {token} {name} {position} {eta} {outlet} {grace} {statusUrl}.
 * TODO(i18n): ta / hi are English copies until the translations arrive.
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
  RES_REMINDER: 'Reminder: your table for {party} at {outlet} is today at {time}. Reply CONFIRM to confirm or CANCEL to cancel.',
  RES_CANCELLED: 'Your booking at {outlet} for {date}, {time} is cancelled.',
  RES_NO_SHOW: "We held your table at {outlet} for {time} but couldn't reach you, so the booking was released.",
  RES_CONFIRM_ACK: 'Thanks {name}, your booking at {outlet} for {date}, {time} is confirmed.',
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
]);

/** Order of the body parameters ({{1}}, {{2}}, ...) of each approved Meta template. */
export const TEMPLATE_PARAMS: Partial<Record<QueueMessageKind, string[]>> = {
  TOKEN_CREATED: ['name', 'token', 'position', 'eta', 'outlet'],
  CALLED: ['name', 'token', 'outlet', 'grace'],
  NO_SHOW: ['token', 'outlet'],
};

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
