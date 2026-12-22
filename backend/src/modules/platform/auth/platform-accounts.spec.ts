/**
 * Platform console accounts are created from the environment only, retired
 * default passwords are switched off on boot, and the demo seed refuses to run
 * in production unless the deploy says it is a demo.
 * Security hardening before selling (Dec 2026).
 */
import * as bcrypt from 'bcrypt';
import {
  ensurePlatformAccounts,
  platformAccountsFromEnv,
  randomPassword,
  retireDefaultPlatformAccounts,
} from '../../../../prisma/platform-accounts';
import { assertDemoSeedAllowed } from '../../../../prisma/seed-guard';

interface Row { id: string; email: string; name: string; role: string; passwordHash: string; isActive: boolean }

/** Just enough of PrismaClient for these helpers. */
function fakePrisma(rows: Row[], devices: { platformUserId: string }[] = []) {
  return {
    rows,
    devices,
    platformUser: {
      findUnique: async ({ where }: any) => rows.find((r) => r.email === where.email) ?? null,
      findMany: async ({ where }: any) => rows.filter((r) => r.isActive === where.isActive),
      create: async ({ data }: any) => {
        const row = { id: `u${rows.length + 1}`, isActive: true, ...data };
        rows.push(row);
        return row;
      },
      update: async ({ where, data }: any) => Object.assign(rows.find((r) => r.id === where.id)!, data),
    },
    platformTrustedDevice: {
      deleteMany: async ({ where }: any) => {
        for (let i = devices.length - 1; i >= 0; i--) if (devices[i].platformUserId === where.platformUserId) devices.splice(i, 1);
      },
    },
  };
}

const strong = 'correct-horse-battery';

describe('platformAccountsFromEnv', () => {
  it('returns nothing when no variable is set', () => {
    expect(platformAccountsFromEnv({})).toEqual([]);
  });

  it('reads the admin and support pairs and lower-cases the email', () => {
    const out = platformAccountsFromEnv({
      PLATFORM_ADMIN_EMAIL: ' Owner@Example.com ', PLATFORM_ADMIN_PASSWORD: strong,
      PLATFORM_SUPPORT_EMAIL: 'help@example.com', PLATFORM_SUPPORT_PASSWORD: strong,
    });
    expect(out.map((a) => [a.email, a.role])).toEqual([['owner@example.com', 'SUPER_ADMIN'], ['help@example.com', 'SUPPORT']]);
  });

  it('refuses half a pair, a short password and a retired default', () => {
    expect(() => platformAccountsFromEnv({ PLATFORM_ADMIN_EMAIL: 'a@b.c' })).toThrow(/set together/);
    expect(() => platformAccountsFromEnv({ PLATFORM_ADMIN_EMAIL: 'a@b.c', PLATFORM_ADMIN_PASSWORD: 'short' })).toThrow(/at least 12/);
    expect(() => platformAccountsFromEnv({ PLATFORM_SUPPORT_EMAIL: 'a@b.c', PLATFORM_SUPPORT_PASSWORD: 'Platform@123' })).toThrow();
  });

  it('makes random passwords long enough and different each time', () => {
    const a = randomPassword();
    expect(a.length).toBeGreaterThanOrEqual(20);
    expect(randomPassword()).not.toBe(a);
  });
});

describe('ensurePlatformAccounts', () => {
  it('creates a missing user with a hashed password and never overwrites an existing one', async () => {
    const existingHash = bcrypt.hashSync('kept-password-123', 4);
    const db = fakePrisma([{ id: 'u1', email: 'owner@example.com', name: 'Owner', role: 'SUPER_ADMIN', passwordHash: existingHash, isActive: true }]);
    const created = await ensurePlatformAccounts(db as any, [
      { email: 'owner@example.com', password: strong, role: 'SUPER_ADMIN', name: 'Super Admin' },
      { email: 'help@example.com', password: strong, role: 'SUPPORT', name: 'Support' },
    ]);
    expect(created).toEqual(['help@example.com']);
    expect(db.rows[0].passwordHash).toBe(existingHash);
    expect(db.rows[1].passwordHash).not.toBe(strong);
    expect(bcrypt.compareSync(strong, db.rows[1].passwordHash)).toBe(true);
  });
});

describe('retireDefaultPlatformAccounts', () => {
  it('switches off only users still on a retired default and forgets their trusted devices', async () => {
    const db = fakePrisma(
      [
        { id: 'u1', email: 'old@x', name: 'Old', role: 'SUPER_ADMIN', passwordHash: bcrypt.hashSync('Platform@123', 4), isActive: true },
        { id: 'u2', email: 'old2@x', name: 'Old2', role: 'SUPPORT', passwordHash: bcrypt.hashSync('Support@123', 4), isActive: true },
        { id: 'u3', email: 'owner@x', name: 'Owner', role: 'SUPER_ADMIN', passwordHash: bcrypt.hashSync(strong, 4), isActive: true },
      ],
      [{ platformUserId: 'u1' }, { platformUserId: 'u3' }],
    );
    expect(await retireDefaultPlatformAccounts(db as any)).toEqual(['old@x', 'old2@x']);
    expect(db.rows.map((r) => r.isActive)).toEqual([false, false, true]);
    expect(db.devices).toEqual([{ platformUserId: 'u3' }]);
    // Running again changes nothing.
    expect(await retireDefaultPlatformAccounts(db as any)).toEqual([]);
  });
});

describe('assertDemoSeedAllowed', () => {
  it('allows the seed outside production', () => {
    expect(() => assertDemoSeedAllowed({ NODE_ENV: 'development' })).not.toThrow();
    expect(() => assertDemoSeedAllowed({})).not.toThrow();
  });

  it('refuses in production unless the deploy says it is a demo', () => {
    expect(() => assertDemoSeedAllowed({ NODE_ENV: 'production' })).toThrow(/Refusing/);
    expect(() => assertDemoSeedAllowed({ NODE_ENV: 'production', SEED_DEMO_DATA: '1' })).toThrow();
    expect(() => assertDemoSeedAllowed({ NODE_ENV: 'production', SEED_DEMO_DATA: 'true' })).not.toThrow();
  });
});
