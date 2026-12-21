import { appLink, guestAppLink } from './app-links';

describe('appLink (QA B-2: links must open on GitHub Pages)', () => {
  const env = { ...process.env };
  afterEach(() => {
    process.env = { ...env };
  });

  it('builds hash links that a static host always serves', () => {
    expect(appLink('https://x.github.io/Enterprise', '/t/abc')).toBe('https://x.github.io/Enterprise/#/t/abc');
    expect(appLink('https://x.github.io/Enterprise/', 't/abc')).toBe('https://x.github.io/Enterprise/#/t/abc');
  });

  it('never doubles the hash when the base already has one', () => {
    expect(appLink('https://x.github.io/Enterprise/#/', '/q/s/p1')).toBe('https://x.github.io/Enterprise/#/q/s/p1');
    expect(appLink('https://x.github.io/Enterprise/#', '/q/s/p1')).toBe('https://x.github.io/Enterprise/#/q/s/p1');
  });

  it('keeps the query string (password reset)', () => {
    expect(appLink('http://app.test', '/reset-password?token=t1')).toBe('http://app.test/#/reset-password?token=t1');
  });

  it('can be switched to path links with APP_LINK_STYLE=path', () => {
    process.env.APP_LINK_STYLE = 'path';
    expect(appLink('http://app.test/', '/t/abc')).toBe('http://app.test/t/abc');
  });

  it('uses GUEST_APP_BASE_URL for guest pages', () => {
    process.env.GUEST_APP_BASE_URL = 'https://g.example/Enterprise/';
    expect(guestAppLink('/book/s/r1')).toBe('https://g.example/Enterprise/#/book/s/r1');
  });
});
