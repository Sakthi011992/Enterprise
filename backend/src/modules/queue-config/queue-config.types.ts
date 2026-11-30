/** Per-outlet walk-in queue configuration (docs/phase-5/PLAN.md 2.2). One row per outlet. */

export type QueueLocale = 'en' | 'ta' | 'hi';
export const QUEUE_LOCALES: readonly QueueLocale[] = ['en', 'ta', 'hi'];

export interface QueueConfigValue {
  /** Master switch for the queue. */
  enabled: boolean;
  /** Blocks SELF joins only; the host can still add tokens. */
  paused: boolean;
  /** Guests may join from their phone (QR on the monitor). */
  selfJoin: boolean;
  /** Minutes a called party has to come to the desk (1 to 60). */
  graceMinutes: number;
  /** Auto no-show this many minutes after the call (0 = off; otherwise at least graceMinutes). */
  autoNoShowAfterMinutes: number;
  /** ETA fallback when there are too few recent seatings (1 to 60). */
  defaultMinutesPerParty: number;
  /** A party must be at least ceil(seats x ratio) to be matched to a table (0 to 1). */
  minFillRatio: number;
  whatsapp: { enabled: boolean };
  smsFallback: { enabled: boolean };
  /** Language of outgoing messages. */
  defaultLocale: QueueLocale;
  monitor: { languages: string[]; promo: string[] };
}

export const DEFAULT_QUEUE_CONFIG: QueueConfigValue = {
  enabled: true,
  paused: false,
  selfJoin: false,
  graceMinutes: 10,
  autoNoShowAfterMinutes: 20,
  defaultMinutesPerParty: 8,
  minFillRatio: 0.5,
  whatsapp: { enabled: true },
  smsFallback: { enabled: false },
  defaultLocale: 'en',
  monitor: {
    languages: ['en', 'ta', 'hi'],
    promo: ['Happy hour at the bar until 8 pm', "Start a bar tab. It moves to your table when you're seated."],
  },
};

/** Merges a stored JSON blob over the defaults, so missing keys (older rows) get default values. */
export function withDefaults(raw: unknown): QueueConfigValue {
  const r = (raw && typeof raw === 'object' ? raw : {}) as Partial<QueueConfigValue> & Record<string, any>;
  const obj = (v: unknown) => (v && typeof v === 'object' ? (v as Record<string, unknown>) : {});
  const d = DEFAULT_QUEUE_CONFIG;
  return {
    ...d,
    ...r,
    whatsapp: { ...d.whatsapp, ...obj(r.whatsapp) },
    smsFallback: { ...d.smsFallback, ...obj(r.smsFallback) },
    monitor: { ...d.monitor, ...obj(r.monitor) },
  } as QueueConfigValue;
}
