/**
 * HTTP edge settings: which web origins may call the API, standard security
 * headers, whether the API map (Swagger) is published, and start-up warnings
 * when a production deploy is more open than it should be.
 *
 * Purpose: shrink what a stranger can do or learn from the public API address.
 * - CORS_ORIGIN: comma-separated web app origins. "*" still works but is
 *   reported at start-up in production; empty in production means no browser
 *   page on another origin may call the API (the Android app and the print
 *   agent are not affected by CORS).
 * - Swagger at /api/docs only outside production, unless SWAGGER_ENABLED=true.
 * - helmet headers; resources may be loaded cross-origin because the web app is
 *   on another domain and shows images from /uploads.
 *
 * Security hardening before selling (Dec 2026).
 */
import type { CorsOptions } from '@nestjs/common/interfaces/external/cors-options.interface';
import type { HelmetOptions } from 'helmet';

type Env = Record<string, string | undefined>;

const isProd = (env: Env) => env.NODE_ENV === 'production';

/** The allowed origins, or '*' for any. Trailing slashes are dropped ("https://x.io/" = "https://x.io"). */
export function corsOrigins(env: Env): string[] | '*' {
  const raw = (env.CORS_ORIGIN ?? '').trim();
  if (raw === '') return isProd(env) ? [] : '*';
  const list = raw
    .split(',')
    .map((s) => s.trim().replace(/\/+$/, ''))
    .filter(Boolean);
  return list.includes('*') ? '*' : list;
}

export function corsOptions(env: Env): CorsOptions {
  const origins = corsOrigins(env);
  if (origins === '*') return { origin: '*' };
  // Answer only for listed origins; others get no CORS headers, so the browser blocks them.
  return { origin: origins.length ? origins : false };
}

export function swaggerEnabled(env: Env): boolean {
  return !isProd(env) || env.SWAGGER_ENABLED === 'true';
}

export function helmetOptions(env: Env): HelmetOptions {
  return {
    // JSON API: a page CSP adds little here and would break Swagger UI in development.
    contentSecurityPolicy: false,
    // The web app (another origin) shows logos and product images from this API.
    crossOriginResourcePolicy: { policy: 'cross-origin' },
    crossOriginEmbedderPolicy: false,
    hsts: isProd(env) ? { maxAge: 15552000, includeSubDomains: true } : false,
  };
}

/** Start-up warnings (names only, never values) for a production deploy that is wider open than intended. */
export function edgeWarnings(env: Env): string[] {
  if (!isProd(env)) return [];
  const out: string[] = [];
  if (corsOrigins(env) === '*') {
    out.push('CORS_ORIGIN is "*": any website can call this API from a browser. Set the web app origins.');
  }
  if (!(env.PLATFORM_ALLOWED_IPS ?? '').trim()) {
    out.push('PLATFORM_ALLOWED_IPS is empty: the platform console accepts sign-ins from any address.');
  }
  if (env.RENDER && !(Number(env.TRUST_PROXY) > 0)) {
    out.push('TRUST_PROXY is not set behind Render: the platform allow-list sees the proxy address.');
  }
  return out;
}
