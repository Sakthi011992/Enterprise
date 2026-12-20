/**
 * Boot step for hosted deploys (run by prisma/demo-start.sh on every start).
 *
 * 1. Switches off platform console users that still use a retired default
 *    password (see platform-accounts.ts).
 * 2. Creates the console users named in PLATFORM_ADMIN_* / PLATFORM_SUPPORT_*
 *    when they do not exist yet.
 *
 * Safe to run any number of times. Logs emails only, never passwords.
 * Security hardening before selling (Dec 2026).
 */
import { PrismaClient } from '@prisma/client';
import { ensurePlatformAccounts, platformAccountsFromEnv, retireDefaultPlatformAccounts } from './platform-accounts';

async function run(): Promise<void> {
  const prisma = new PrismaClient();
  try {
    const retired = await retireDefaultPlatformAccounts(prisma);
    if (retired.length) {
      console.log(JSON.stringify({ level: 'warn', msg: 'platform.accounts.retired', count: retired.length, emails: retired }));
    }
    const created = await ensurePlatformAccounts(prisma, platformAccountsFromEnv(process.env));
    if (created.length) {
      console.log(JSON.stringify({ level: 'info', msg: 'platform.accounts.created', emails: created }));
    }
    const active = await prisma.platformUser.count({ where: { isActive: true, role: 'SUPER_ADMIN' } });
    if (active === 0) {
      console.log(JSON.stringify({
        level: 'warn',
        msg: 'platform.accounts.none',
        hint: 'No active Super Admin. Set PLATFORM_ADMIN_EMAIL and PLATFORM_ADMIN_PASSWORD and restart to create one.',
      }));
    }
  } finally {
    await prisma.$disconnect();
  }
}

run().catch((e) => {
  // A bad PLATFORM_* value must stop the deploy rather than start without a console user.
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
});
