/**
 * Links into the web app that we send to people (table QR codes, WhatsApp queue and booking links, online order
 * tracking, password reset and invites). Added by the QA B-2 fix (Dec 2026).
 *
 * Why the `#`: the Flutter web app uses hash routes (`https://host/Enterprise/#/t/abc`). A static host such as
 * GitHub Pages has no file at `/Enterprise/t/abc`, so a path link opened a "page not found". Hash links always
 * load index.html. The web build also ships a 404.html that turns old path links into hash links, so QR codes
 * printed before this fix keep working.
 *
 * Set APP_LINK_STYLE=path only if the app is ever served with path routes and a server-side fallback.
 */

const DEFAULT_GUEST_BASE = 'http://localhost:8080';

/**
 * Joins a base URL and an app route.
 * Example: appLink('https://x.github.io/Enterprise/', '/t/abc') === 'https://x.github.io/Enterprise/#/t/abc'.
 * A base that already ends in `#` or `/#` is not given a second one.
 */
export function appLink(base: string, route: string): string {
  const root = base.trim().replace(/\/?#?\/?$/, '');
  const path = route.startsWith('/') ? route : `/${route}`;
  if ((process.env.APP_LINK_STYLE ?? '').toLowerCase() === 'path') return `${root}${path}`;
  return `${root}/#${path}`;
}

/** A link into the guest-facing pages, on GUEST_APP_BASE_URL. */
export function guestAppLink(route: string): string {
  return appLink(process.env.GUEST_APP_BASE_URL || DEFAULT_GUEST_BASE, route);
}
