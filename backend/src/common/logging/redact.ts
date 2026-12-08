/**
 * PII redaction at source (docs/phase-11/PLAN.md 2.3). Used by the JSON logger, diagnostic events, support logs and
 * tickets, so nothing downstream ever sees an unmasked phone, e-mail, card, token, PIN, password or amount.
 */
export const MASK = '•••';

/** Keys whose values are masked completely by `redactObject`. */
export const SENSITIVE_KEY = /name|phone|email|card|pin|password|token|otp|address/i;

const MAX_DEPTH = 8;

// An ISO date or timestamp is matched first so it is left alone; then a run of 7+ digits with single spaces or dashes
// between them (phones, cards). Not preceded or followed by a word character or dash, so ids and UUIDs survive.
const DIGIT_RUN = /\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?|(?<![\w-])\+?\d(?:[ -]?\d){6,}(?![\w-])/g;

const JWT = /\beyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]*/g;
const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/g;
const SECRET_PAIR =
  /\b(pin|password|passwd|pwd|otp|secret|token|api[_-]?key|name|(?:customer|display|guest)[_-]?name|phone|mobile)("?\s*[=:]\s*)("[^"]*"|'[^']*'|[^\s,;&}\]]+)/gi;
const AMOUNT = /₹\s?\d[\d,]*(?:\.\d+)?/g;

/** `••••` plus the last four digits of `digits`. */
export function maskDigits(raw: string): string {
  const digits = raw.replace(/\D/g, '');
  return `••••${digits.slice(-4)}`;
}

function maskRun(run: string): string {
  if (/^\d{4}-\d{2}-\d{2}/.test(run)) return run;
  const n = run.replace(/\D/g, '').length;
  if (run.startsWith('+')) return n >= 8 && n <= 15 ? maskDigits(run) : run;
  if (n >= 13 && n <= 19) return '[card]';
  if (n >= 10 && n <= 12) return maskDigits(run);
  return run;
}

/**
 * Masks, in order: JWT-like tokens, `pin=` / `password=` / `otp=` / `token=` / `name=` / `phone=` pairs, e-mails, `₹` amounts, card-like
 * digit runs (13 to 19 digits, spaces or dashes allowed) and phone numbers (10 to 12 digits, or 8 to 15 after a `+`),
 * which keep their last four digits (`••••7720`).
 */
export function redact(text: string): string {
  if (text === null || text === undefined) return text;
  return String(text)
    .replace(JWT, '[token]')
    .replace(SECRET_PAIR, (_m, key: string, sep: string) => `${key}${sep}${MASK}`)
    .replace(EMAIL, '[email]')
    .replace(AMOUNT, '₹•••')
    .replace(DIGIT_RUN, maskRun);
}

function maskValue(key: string, value: unknown): unknown {
  if (value === null || value === undefined) return value;
  if (typeof value === 'string' && /phone/i.test(key) && value.replace(/\D/g, '').length >= 4) return maskDigits(value);
  return MASK;
}

function walk(value: unknown, depth: number, seen: WeakSet<object>): unknown {
  if (typeof value === 'string') return redact(value);
  if (value === null || typeof value !== 'object') return value;
  if (value instanceof Date) return value;
  if (seen.has(value)) return '[Circular]';
  if (depth >= MAX_DEPTH) return '[Truncated]';
  seen.add(value);
  let out: unknown;
  if (Array.isArray(value)) {
    out = value.map((v) => walk(v, depth + 1, seen));
  } else {
    const copy: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      copy[k] = SENSITIVE_KEY.test(k) ? maskValue(k, v) : walk(v, depth + 1, seen);
    }
    out = copy;
  }
  seen.delete(value);
  return out;
}

/**
 * A deep copy of `obj` where the values of keys matching `SENSITIVE_KEY` are masked (a phone keeps its last four
 * digits) and every other string goes through `redact`. Dates are kept; cycles become "[Circular]" and anything deeper
 * than 8 levels "[Truncated]". The input is never changed.
 */
export function redactObject<T>(obj: T): T {
  return walk(obj, 0, new WeakSet<object>()) as T;
}
