/** Production refuses to start with missing, example or shared secrets. Security hardening (Dec 2026). */
import { assertProductionSecrets, productionSecretProblems } from './production-secrets';

const good = {
  NODE_ENV: 'production',
  JWT_ACCESS_SECRET: 'a'.repeat(40),
  JWT_REFRESH_SECRET: 'b'.repeat(40),
  GUEST_JWT_SECRET: 'c'.repeat(40),
  PLATFORM_JWT_SECRET: 'd'.repeat(40),
};

describe('production secrets', () => {
  it('checks nothing outside production', () => {
    expect(productionSecretProblems({ NODE_ENV: 'development' })).toEqual([]);
    expect(() => assertProductionSecrets({})).not.toThrow();
  });

  it('accepts four long, different secrets', () => {
    expect(() => assertProductionSecrets(good)).not.toThrow();
  });

  it('names every missing, short, example or repeated secret without printing values', () => {
    const problems = productionSecretProblems({
      ...good,
      PLATFORM_JWT_SECRET: undefined,
      GUEST_JWT_SECRET: 'short',
      JWT_REFRESH_SECRET: good.JWT_ACCESS_SECRET,
    });
    expect(problems).toEqual([
      'JWT_REFRESH_SECRET is the same as JWT_ACCESS_SECRET; each must be different',
      'GUEST_JWT_SECRET is shorter than 32 characters',
      'PLATFORM_JWT_SECRET is not set',
    ]);
    expect(() => assertProductionSecrets({ ...good, JWT_ACCESS_SECRET: 'change-me-access-secret-0123456789' })).toThrow(
      /JWT_ACCESS_SECRET looks like an example value/,
    );
    try {
      assertProductionSecrets({ ...good, GUEST_JWT_SECRET: 'short' });
    } catch (e: any) {
      expect(e.message).not.toContain('short.');
      expect(e.message).not.toContain('aaaa');
    }
  });
});
