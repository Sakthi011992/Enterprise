/** Audience of platform access and refresh tokens. The tenant JWT strategy rejects it, the platform guard requires it. */
export const PLATFORM_AUD = 'platform';
/** Audience of the short-lived token between the password step and the authenticator code step. */
export const PLATFORM_CHALLENGE_AUD = 'platform-challenge';

export type PlatformRoleName = 'SUPER_ADMIN' | 'SUPPORT';

/** Set on the request by PlatformAuthGuard (`req.platformUser`). */
export interface PlatformUserCtx {
  id: string;
  email: string;
  role: PlatformRoleName;
}

/** Claims of a platform access or refresh token. */
export interface PlatformTokenClaims {
  sub: string;
  email: string;
  role: PlatformRoleName;
  /** 'access' (default) or 'refresh'. */
  typ?: 'access' | 'refresh';
}

/** Claims of the login challenge. `es` carries the proposed secret while enrolling. */
export interface PlatformChallengeClaims {
  sub: string;
  step: 'TOTP_REQUIRED' | 'TOTP_ENROL';
  es?: string;
}

export const TRUST_HEADER = 'x-platform-trust';
export const TRUST_TTL_MS = 12 * 60 * 60 * 1000;
export const MAX_LOGIN_FAILURES = 5;
export const LOCKOUT_MS = 15 * 60 * 1000;
export const INVOICE_DUE_DAYS = 7;
export const INVITE_TTL_MS = 72 * 60 * 60 * 1000;
