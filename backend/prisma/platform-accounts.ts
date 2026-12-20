/**
 * Platform console accounts: how they are created and kept safe.
 *
 * Purpose: platform console users (Super Admin, Support) see every tenant, so
 * their passwords must never come from source code. This file is shared by the
 * seed and by the boot step `secure-platform-accounts.ts`.
 *
 * - `ensurePlatformAccountsFromEnv` creates the console users named in the
 *   environment (PLATFORM_ADMIN_EMAIL / PLATFORM_ADMIN_PASSWORD and, optionally,
 *   PLATFORM_SUPPORT_EMAIL / PLATFORM_SUPPORT_PASSWORD). It never overwrites an
 *   existing user, so changing the variable later does not reset a password.
 * - `retireDefaultPlatformAccounts` switches off any console user that still has
 *   one of the passwords older versions of the seed used. Those values are in the
 *   repository's history, so they must be treated as public.
 *
 * Security hardening before selling (Dec 2026).
 */
import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { randomBytes } from 'crypto';

/** Shortest password accepted for a console user created from the environment. */
export const MIN_PLATFORM_PASSWORD_LENGTH = 12;

/**
 * Passwords the seed used to give console users before Dec 2026. Kept only so
 * that `retireDefaultPlatformAccounts` can find and switch off accounts that
 * still use them. Never use these to create an account.
 */
const RETIRED_DEFAULT_PASSWORDS = ['Platform@123', 'Support@123'];

type PlatformRole = 'SUPER_ADMIN' | 'SUPPORT';

export interface PlatformAccountSpec {
  email: string;
  password: string;
  role: PlatformRole;
  name: string;
}

export type Env = Record<string, string | undefined>;

/**
 * Reads the console users to create from the environment. A pair with only the
 * email or only the password set is an error, so a typo is not silently ignored.
 */
export function platformAccountsFromEnv(env: Env): PlatformAccountSpec[] {
  const pairs: { prefix: string; role: PlatformRole; name: string }[] = [
    { prefix: 'PLATFORM_ADMIN', role: 'SUPER_ADMIN', name: 'Super Admin' },
    { prefix: 'PLATFORM_SUPPORT', role: 'SUPPORT', name: 'Support' },
  ];
  const out: PlatformAccountSpec[] = [];
  for (const p of pairs) {
    const email = env[`${p.prefix}_EMAIL`]?.trim().toLowerCase();
    const password = env[`${p.prefix}_PASSWORD`];
    if (!email && !password) continue;
    if (!email || !password) {
      throw new Error(`${p.prefix}_EMAIL and ${p.prefix}_PASSWORD must be set together.`);
    }
    assertStrongPassword(`${p.prefix}_PASSWORD`, password);
    out.push({ email, password, role: p.role, name: p.name });
  }
  return out;
}

export function assertStrongPassword(label: string, password: string): void {
  if (password.length < MIN_PLATFORM_PASSWORD_LENGTH) {
    throw new Error(`${label} must be at least ${MIN_PLATFORM_PASSWORD_LENGTH} characters.`);
  }
  if (RETIRED_DEFAULT_PASSWORDS.includes(password)) {
    throw new Error(`${label} is a retired default password; choose another.`);
  }
}

/** A random password for local development seeds, shown once on the console. */
export function randomPassword(): string {
  return randomBytes(18).toString('base64url');
}

/**
 * Creates each console user that does not exist yet. TOTP is not enrolled: the
 * first sign-in enrols it. Returns the emails that were created.
 */
export async function ensurePlatformAccounts(
  prisma: PrismaClient,
  accounts: PlatformAccountSpec[],
): Promise<string[]> {
  const created: string[] = [];
  for (const a of accounts) {
    const existing = await prisma.platformUser.findUnique({ where: { email: a.email } });
    if (existing) continue;
    await prisma.platformUser.create({
      data: { email: a.email, name: a.name, role: a.role, passwordHash: await bcrypt.hash(a.password, 10) },
    });
    created.push(a.email);
  }
  return created;
}

/**
 * Switches off every active console user whose password is still a retired
 * default, and forgets its trusted devices. Returns the emails switched off.
 * The account is kept (not deleted) so its audit history stays readable.
 */
export async function retireDefaultPlatformAccounts(prisma: PrismaClient): Promise<string[]> {
  const users = await prisma.platformUser.findMany({ where: { isActive: true } });
  const retired: string[] = [];
  for (const u of users) {
    let matches = false;
    for (const pw of RETIRED_DEFAULT_PASSWORDS) {
      if (await bcrypt.compare(pw, u.passwordHash)) {
        matches = true;
        break;
      }
    }
    if (!matches) continue;
    await prisma.platformUser.update({ where: { id: u.id }, data: { isActive: false } });
    await prisma.platformTrustedDevice.deleteMany({ where: { platformUserId: u.id } });
    retired.push(u.email);
  }
  return retired;
}
