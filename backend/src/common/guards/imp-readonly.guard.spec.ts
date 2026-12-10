import { assertImpersonationReadOnly, impersonatorOf } from './imp-readonly.guard';

const token = (payload: object) => `${Buffer.from('{"alg":"HS256"}').toString('base64url')}.${Buffer.from(JSON.stringify(payload)).toString('base64url')}.sig`;
const req = (method: string, payload: object | null, user?: any) => ({
  method,
  headers: payload ? { authorization: `Bearer ${token(payload)}` } : {},
  user,
});

function thrown(fn: () => void): any {
  try {
    fn();
  } catch (e) {
    return e;
  }
  return null;
}

describe('impersonation read-only', () => {
  it('reads the imp claim, ignoring garbage', () => {
    expect(impersonatorOf(`Bearer ${token({ imp: 'pu1' })}`)).toBe('pu1');
    expect(impersonatorOf(`Bearer ${token({ sub: 'u' })}`)).toBeNull();
    expect(impersonatorOf('Bearer not.a.jwt')).toBeNull();
    expect(impersonatorOf(undefined)).toBeNull();
  });

  it('refuses every non-GET for an imp token with 403 READ_ONLY_SESSION', () => {
    for (const m of ['POST', 'PUT', 'PATCH', 'DELETE']) {
      const e = thrown(() => assertImpersonationReadOnly(req(m, { imp: 'pu1' })));
      expect(e.getStatus()).toBe(403);
      expect(e.getResponse().code).toBe('READ_ONLY_SESSION');
    }
  });

  it('lets GET through and caps every permission at VIEW', () => {
    const user = { permissions: { 'menu.edit': { level: 'EDIT', limit: null }, 'sales.void': { level: 'NONE', limit: null }, 'sales.discount.give': { level: 'LIMITED', limit: 10 } } };
    expect(() => assertImpersonationReadOnly(req('GET', { imp: 'pu1' }, user))).not.toThrow();
    expect(user.permissions).toEqual({ 'menu.edit': { level: 'VIEW', limit: null }, 'sales.void': { level: 'NONE', limit: null }, 'sales.discount.give': { level: 'VIEW', limit: null } });
  });

  it('does not touch normal tokens', () => {
    expect(() => assertImpersonationReadOnly(req('POST', { sub: 'u1' }))).not.toThrow();
    expect(() => assertImpersonationReadOnly(req('POST', null))).not.toThrow();
  });
});
