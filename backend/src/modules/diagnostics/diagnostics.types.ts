import type { DiagLevelName, DiagSeverityName, DiagSourceName } from '../saas/saas-math';

export type DiagEventInput = {
  tenantId: string;
  outletId?: string | null;
  deviceId?: string | null;
  source: DiagSourceName;
  severity: DiagSeverityName;
  code?: string | null;
  message: string;
  featureKey?: string | null;
  flagKeys?: string[];
  requestId?: string | null;
  appVersion?: string | null;
  durationMs?: number | null;
  context?: Record<string, unknown> | null;
};

export const DIAG_LEVELS: DiagLevelName[] = ['OFF', 'ERRORS_ONLY', 'STANDARD', 'FULL_DIAGNOSTIC'];
export const DAY_MS = 24 * 60 * 60_000;
export const HOUR_MS = 60 * 60_000;
export const MINUTE_MS = 60_000;

/** Level + window used by `consentAllows`. */
export type EffectiveConsent = { level: DiagLevelName; fullUntil: Date | null };

export const MAX_MESSAGE = 500;
export const MAX_CLIENT_EVENTS = 50;
