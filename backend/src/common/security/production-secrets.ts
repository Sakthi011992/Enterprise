/**
 * Refuses to start a production server with missing, weak or shared secrets.
 *
 * Purpose: tokens for staff, guests and the platform console are signed with
 * these keys. A key left empty, left at an example value, or reused for two
 * kinds of token would let someone forge sign-ins. Outside production nothing
 * is checked, so local development keeps working with the example .env.
 *
 * Security hardening before selling (Dec 2026).
 */

export const REQUIRED_PRODUCTION_SECRETS = [
  'JWT_ACCESS_SECRET',
  'JWT_REFRESH_SECRET',
  'GUEST_JWT_SECRET',
  'PLATFORM_JWT_SECRET',
] as const;

/** Shortest secret accepted in production (Render's generated values are much longer). */
export const MIN_SECRET_LENGTH = 32;

/** Fragments of the example values in .env.example and older defaults. */
const PLACEHOLDER_HINTS = ['change-me', 'changeme', 'secret', 'example', 'your-'];

/** Returns the problems found; empty when the secrets are fine or this is not production. */
export function productionSecretProblems(env: Record<string, string | undefined>): string[] {
  if (env.NODE_ENV !== 'production') return [];
  const problems: string[] = [];
  const seen = new Map<string, string>();
  for (const key of REQUIRED_PRODUCTION_SECRETS) {
    const value = env[key] ?? '';
    if (!value) {
      problems.push(`${key} is not set`);
      continue;
    }
    if (value.length < MIN_SECRET_LENGTH) problems.push(`${key} is shorter than ${MIN_SECRET_LENGTH} characters`);
    const lower = value.toLowerCase();
    if (value.length < 48 && PLACEHOLDER_HINTS.some((h) => lower.includes(h))) {
      problems.push(`${key} looks like an example value`);
    }
    const other = seen.get(value);
    if (other) problems.push(`${key} is the same as ${other}; each must be different`);
    else seen.set(value, key);
  }
  return problems;
}

/** Throws with every problem listed (names only, never the values). */
export function assertProductionSecrets(env: Record<string, string | undefined> = process.env): void {
  const problems = productionSecretProblems(env);
  if (problems.length) {
    throw new Error(`Refusing to start in production: ${problems.join('; ')}.`);
  }
}
