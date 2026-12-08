import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { decryptSecret, totpCode } from '../../../common/crypto/totp';
import { assertNotPlatformToken } from '../../auth/jwt.strategy';
import { codeOf, config, fakeAudit } from '../platform-test-kit';
import { ipAllowed } from './ip-allow';
import { LoginThrottle } from './login-throttle';
import { PlatformRoles } from './platform.decorators';
import { PlatformAuthGuard } from './platform-auth.guard';
import { PlatformAuthService } from './platform-auth.service';
import { PlatformTokenService } from './platform-token.service';

const KEY = '0'.repeat(64);
const T0 = new Date('2026-12-10T10:00:00.000Z');
const client = { ip: '10.0.0.5', userAgent: 'jest' };

class FakeRepo {
  users: any[] = [];
  trusted: any[] = [];
  findUserByEmail = async (e: string) => this.users.find((u) => u.email === e.trim().toLowerCase()) ?? null;
  findUserById = async (id: string) => this.users.find((u) => u.id === id) ?? null;
  updateUser = async (id: string, d: any) => Object.assign(this.users.find((u) => u.id === id), d);
  createTrusted = async (d: any) => (this.trusted.push(d), d);
  findTrusted = async (uid: string, hash: string, now: Date) => this.trusted.find((t) => t.platformUserId === uid && t.tokenHash === hash && t.expiresAt > now) ?? null;
  deleteTrustedByHash = async (h: string) => (this.trusted = this.trusted.filter((t) => t.tokenHash !== h));
  deleteTrustedForUser = async (id: string) => (this.trusted = this.trusted.filter((t) => t.platformUserId !== id));
}

function setup(env: Record<string, string> = {}) {
  process.env.CHANNEL_SECRET_KEY = KEY;
  const cfg = config({ JWT_ACCESS_SECRET: 'tenant-secret', ...env });
  const repo = new FakeRepo();
  repo.users = [
    { id: 'u1', email: 'superadmin@platform.local', name: 'Super', role: 'SUPER_ADMIN', isActive: true, totpEnabled: false, totpSecretEnc: null, passwordHash: bcrypt.hashSync('Platform@123', 4) },
    { id: 'u2', email: 'support@platform.local', name: 'Support', role: 'SUPPORT', isActive: true, totpEnabled: false, totpSecretEnc: null, passwordHash: bcrypt.hashSync('Support@123', 4) },
  ];
  const jwt = new JwtService({});
  const tokens = new PlatformTokenService(jwt, cfg);
  const audit = fakeAudit();
  const svc = new PlatformAuthService(repo as any, tokens, audit, cfg);
  let now = T0;
  svc.clock = () => now;
  const guard = new PlatformAuthGuard(new Reflector(), tokens, repo as any, cfg);
  return { svc, repo, tokens, jwt, guard, audit, cfg, setNow: (d: Date) => (now = d) };
}

function ctx(handler: () => void, cls: new () => unknown, headers: Record<string, string>, ip = '10.0.0.5'): any {
  const req: any = { headers, ip };
  return { req, switchToHttp: () => ({ getRequest: () => req }), getHandler: () => handler, getClass: () => cls };
}

class Sample {
  @PlatformRoles('SUPER_ADMIN')
  editPlan() {}
  read() {}
}

async function enrolAndSignIn(s: ReturnType<typeof setup>, trust = false) {
  const step1: any = await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client);
  expect(step1.step).toBe('TOTP_ENROL');
  const code = totpCode(step1.enrol.secret, T0);
  const done: any = await s.svc.verify(step1.challenge, code, trust, client);
  return { secret: step1.enrol.secret as string, done };
}

describe('sign-in', () => {
  it('first sign-in enrols TOTP (secret + otpauth URL), a correct code stores it sealed and returns tokens', async () => {
    const s = setup();
    const step1: any = await s.svc.login('SuperAdmin@platform.local', 'Platform@123', undefined, client);
    expect(step1.enrol.otpauthUrl).toContain('otpauth://totp/');
    const done: any = await s.svc.verify(step1.challenge, totpCode(step1.enrol.secret, T0), false, client);
    expect(done.user).toMatchObject({ email: 'superadmin@platform.local', role: 'SUPER_ADMIN' });
    expect(done.trustToken).toBeUndefined();
    expect(s.repo.users[0].totpEnabled).toBe(true);
    expect(s.repo.users[0].totpSecretEnc).not.toContain(step1.enrol.secret);
    expect(decryptSecret(s.repo.users[0].totpSecretEnc)).toBe(step1.enrol.secret);
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'LOGIN_SUCCESS', platformUserId: 'u1' }));
    const claims = await s.tokens.verifyAccess(done.accessToken);
    expect(claims).toMatchObject({ sub: 'u1', role: 'SUPER_ADMIN' });
  });

  it('a wrong code is 401 TOTP_INVALID with the friendly message and nothing is enrolled', async () => {
    const s = setup();
    const step1: any = await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client);
    const r = await codeOf(s.svc.verify(step1.challenge, '000000', false, client));
    expect(r).toEqual({ status: 401, code: 'TOTP_INVALID' });
    expect(s.repo.users[0].totpEnabled).toBe(false);
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'TOTP_FAILED' }));
  });

  it('later sign-ins ask for the code (TOTP_REQUIRED); trust-this-browser skips it for 12 h, not after', async () => {
    const s = setup();
    const { secret, done } = await enrolAndSignIn(s, true);
    expect(typeof done.trustToken).toBe('string');
    expect(s.repo.trusted[0].tokenHash).not.toBe(done.trustToken); // only the hash is stored
    expect(s.repo.trusted[0].expiresAt).toEqual(new Date(T0.getTime() + 12 * 3600_000));

    const again: any = await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client);
    expect(again.step).toBe('TOTP_REQUIRED');
    const ok: any = await s.svc.verify(again.challenge, totpCode(secret, T0), false, client);
    expect(ok.accessToken).toBeTruthy();

    const trusted: any = await s.svc.login('superadmin@platform.local', 'Platform@123', done.trustToken, client);
    expect(trusted.step).toBe('DONE');
    expect(trusted.accessToken).toBeTruthy();
    const other: any = await s.svc.login('superadmin@platform.local', 'Platform@123', 'not-the-token', client);
    expect(other.step).toBe('TOTP_REQUIRED');

    s.setNow(new Date(T0.getTime() + 12 * 3600_000 + 1000));
    const expired: any = await s.svc.login('superadmin@platform.local', 'Platform@123', done.trustToken, client);
    expect(expired.step).toBe('TOTP_REQUIRED');
  });

  it('5 failures lock the e-mail for 15 minutes (TOO_MANY_ATTEMPTS, even with the right password); then it works', async () => {
    const s = setup();
    for (let i = 0; i < 5; i++) expect(await codeOf(s.svc.login('superadmin@platform.local', 'wrong', undefined, client))).toEqual({ status: 401, code: 'INVALID_CREDENTIALS' });
    expect(await codeOf(s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client))).toEqual({ status: 429, code: 'TOO_MANY_ATTEMPTS' });
    s.setNow(new Date(T0.getTime() + 14 * 60_000));
    expect((await codeOf(s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client))).status).toBe(429);
    s.setNow(new Date(T0.getTime() + 15 * 60_000 + 1));
    const r: any = await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client);
    expect(r.step).toBe('TOTP_ENROL');
  });

  it('wrong codes count toward the same lockout', async () => {
    const s = setup();
    const step1: any = await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, client);
    for (let i = 0; i < 5; i++) await codeOf(s.svc.verify(step1.challenge, '111111', false, client));
    expect((await codeOf(s.svc.verify(step1.challenge, totpCode(step1.enrol.secret, T0), false, client))).code).toBe('TOO_MANY_ATTEMPTS');
  });

  it('IP allowlist: exact and CIDR; others get 403 IP_NOT_ALLOWED', async () => {
    const s = setup({ PLATFORM_ALLOWED_IPS: '203.0.113.7, 10.1.0.0/16' });
    expect(await codeOf(s.svc.login('superadmin@platform.local', 'Platform@123', undefined, { ip: '198.51.100.1' }))).toEqual({ status: 403, code: 'IP_NOT_ALLOWED' });
    expect(((await s.svc.login('superadmin@platform.local', 'Platform@123', undefined, { ip: '10.1.200.3' })) as any).step).toBe('TOTP_ENROL');
    expect(ipAllowed('::ffff:203.0.113.7', ['203.0.113.7'])).toBe(true);
    expect(ipAllowed('10.2.0.1', ['10.1.0.0/16'])).toBe(false);
    expect(ipAllowed('1.2.3.4', [])).toBe(true);
    expect(ipAllowed(undefined, ['1.2.3.4'])).toBe(false);
  });

  it('reset-2fa clears the authenticator and trusted browsers, and not for yourself', async () => {
    const s = setup();
    const { done } = await enrolAndSignIn(s, true);
    expect(done.accessToken).toBeTruthy();
    expect(await codeOf(s.svc.reset2fa('u1', 'u1', client))).toMatchObject({ status: 400 });
    await s.svc.reset2fa('u1', 'u2', client);
    expect(s.repo.users[0]).toMatchObject({ totpEnabled: false, totpSecretEnc: null });
    expect(s.repo.trusted).toHaveLength(0);
  });
});

describe('audience separation', () => {
  it('the platform guard accepts a platform token and sets req.platformUser', async () => {
    const s = setup();
    const { done } = await enrolAndSignIn(s);
    const c = ctx(Sample.prototype.read, Sample, { authorization: `Bearer ${done.accessToken}` });
    await expect(s.guard.canActivate(c)).resolves.toBe(true);
    expect(c.req.platformUser).toEqual({ id: 'u1', email: 'superadmin@platform.local', role: 'SUPER_ADMIN' });
  });

  it('the platform guard rejects a tenant token (tenant secret, no audience) and a platform-secret token without the audience', async () => {
    const s = setup();
    const tenantToken = await s.jwt.signAsync({ sub: 'u1', tenantId: 't1', outletId: 'o1' }, { secret: 'tenant-secret' });
    const noAud = await s.jwt.signAsync({ sub: 'u1', email: 'x', role: 'SUPER_ADMIN', typ: 'access' }, { secret: s.cfg.jwtSecret() });
    const refresh = await s.tokens.signRefresh({ sub: 'u1', email: 'x', role: 'SUPER_ADMIN' });
    for (const t of [tenantToken, noAud, refresh]) {
      expect(await codeOf(s.guard.canActivate(ctx(Sample.prototype.read, Sample, { authorization: `Bearer ${t}` })))).toEqual({ status: 401, code: 'PLATFORM_AUTH_REQUIRED' });
    }
    expect((await codeOf(s.guard.canActivate(ctx(Sample.prototype.read, Sample, {})))).status).toBe(401);
  });

  it('the tenant strategy rejects tokens with aud platform (and platform-challenge)', () => {
    expect(() => assertNotPlatformToken({ aud: 'platform', sub: 'u1' })).toThrow();
    expect(() => assertNotPlatformToken({ aud: ['x', 'platform-challenge'] })).toThrow();
    expect(() => assertNotPlatformToken({ sub: 'u1', tenantId: 't1' })).not.toThrow();
    expect(() => assertNotPlatformToken(null)).not.toThrow();
  });

  it('the guard checks the IP allowlist on every request', async () => {
    const s = setup({ PLATFORM_ALLOWED_IPS: '10.0.0.5' });
    const { done } = await enrolAndSignIn(s);
    const c = ctx(Sample.prototype.read, Sample, { authorization: `Bearer ${done.accessToken}` }, '9.9.9.9');
    expect(await codeOf(s.guard.canActivate(c))).toEqual({ status: 403, code: 'IP_NOT_ALLOWED' });
  });
});

describe('roles', () => {
  it('SUPPORT gets 403 PLATFORM_FORBIDDEN on a SUPER_ADMIN route (plan edits) but can read; SUPER_ADMIN passes', async () => {
    const s = setup();
    const support = await s.tokens.signAccess({ sub: 'u2', email: 'support@platform.local', role: 'SUPPORT' });
    const admin = await s.tokens.signAccess({ sub: 'u1', email: 'superadmin@platform.local', role: 'SUPER_ADMIN' });
    const edit = (t: string) => ctx(Sample.prototype.editPlan, Sample, { authorization: `Bearer ${t}` });
    expect(await codeOf(s.guard.canActivate(edit(support)))).toEqual({ status: 403, code: 'PLATFORM_FORBIDDEN' });
    await expect(s.guard.canActivate(ctx(Sample.prototype.read, Sample, { authorization: `Bearer ${support}` }))).resolves.toBe(true);
    await expect(s.guard.canActivate(edit(admin))).resolves.toBe(true);
  });

  it('the live role wins over the token claim (a demoted admin loses access at once)', async () => {
    const s = setup();
    const t = await s.tokens.signAccess({ sub: 'u1', email: 'superadmin@platform.local', role: 'SUPER_ADMIN' });
    s.repo.users[0].role = 'SUPPORT';
    expect((await codeOf(s.guard.canActivate(ctx(Sample.prototype.editPlan, Sample, { authorization: `Bearer ${t}` })))).code).toBe('PLATFORM_FORBIDDEN');
  });
});

describe('LoginThrottle', () => {
  it('locks after the limit, forgets after the lockout and resets on success', () => {
    const t = new LoginThrottle(3, 1000);
    expect(t.fail('A@x', 0)).toBeNull();
    expect(t.fail('a@x', 0)).toBeNull();
    expect(t.fail('a@x', 0)).toBe(1000);
    expect(t.lockedUntil('A@X', 500)).toBe(1000);
    expect(t.lockedUntil('a@x', 1000)).toBeNull();
    t.fail('b@x', 0);
    t.reset('b@x');
    expect(t.fail('b@x', 0)).toBeNull();
  });
});
