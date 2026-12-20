/**
 * Stops the demo seed from running on a production deploy by accident.
 *
 * Purpose: prisma/seed.ts creates demo venues, staff with well-known passwords
 * and PINs, and a guest code that are printed in the repository. That is right
 * for a demo and wrong for a real venue. In production the seed only runs when
 * the deploy says, on purpose, that it is a demo (SEED_DEMO_DATA=true).
 *
 * Security hardening before selling (Dec 2026).
 */
export function assertDemoSeedAllowed(env: Record<string, string | undefined>): void {
  if (env.NODE_ENV !== 'production') return;
  if (env.SEED_DEMO_DATA === 'true') return;
  throw new Error(
    'Refusing to seed demo data in production. The seed creates demo staff with public passwords. ' +
      'Set SEED_DEMO_DATA=true only on a demo deploy.',
  );
}
