/** CORS, API docs, headers and start-up warnings. Security hardening (Dec 2026). */
import { corsOptions, corsOrigins, edgeWarnings, helmetOptions, swaggerEnabled } from './http-hardening';

const prod = { NODE_ENV: 'production' };

describe('http hardening', () => {
  it('reads CORS origins: list, trailing slash dropped, "*" kept, empty is any locally and none in production', () => {
    expect(corsOrigins({ CORS_ORIGIN: 'https://a.io/, https://b.io' })).toEqual(['https://a.io', 'https://b.io']);
    expect(corsOrigins({ CORS_ORIGIN: '*' })).toBe('*');
    expect(corsOrigins({})).toBe('*');
    expect(corsOrigins(prod)).toEqual([]);
    expect(corsOptions(prod)).toEqual({ origin: false });
    expect(corsOptions({ ...prod, CORS_ORIGIN: 'https://a.io' })).toEqual({ origin: ['https://a.io'] });
  });

  it('publishes the API docs only outside production unless asked', () => {
    expect(swaggerEnabled({})).toBe(true);
    expect(swaggerEnabled(prod)).toBe(false);
    expect(swaggerEnabled({ ...prod, SWAGGER_ENABLED: 'true' })).toBe(true);
  });

  it('lets the web app load images cross-origin and sends HSTS only in production', () => {
    expect(helmetOptions({}).crossOriginResourcePolicy).toEqual({ policy: 'cross-origin' });
    expect(helmetOptions({}).hsts).toBe(false);
    expect(helmetOptions(prod).hsts).toMatchObject({ maxAge: 15552000 });
  });

  it('warns in production about an open CORS, an open console and a missing proxy setting on Render', () => {
    expect(edgeWarnings({ CORS_ORIGIN: '*' })).toEqual([]);
    const w = edgeWarnings({ ...prod, CORS_ORIGIN: '*', RENDER: 'true' });
    expect(w.join(' ')).toMatch(/CORS_ORIGIN/);
    expect(w.join(' ')).toMatch(/PLATFORM_ALLOWED_IPS/);
    expect(w.join(' ')).toMatch(/TRUST_PROXY/);
    expect(edgeWarnings({ ...prod, CORS_ORIGIN: 'https://a.io', PLATFORM_ALLOWED_IPS: '1.2.3.4', RENDER: 'true', TRUST_PROXY: '1' })).toEqual([]);
  });
});
