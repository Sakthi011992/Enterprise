import { CanActivate, ExecutionContext, Injectable } from '@nestjs/common';
import { apiError } from '../filters/api-error';

/** Claim set by support's "view as tenant" (PLAN 2.6): the platform user who is looking. */
export function impersonatorOf(authorization: string | undefined): string | null {
  const m = /^Bearer\s+(.+)$/i.exec(authorization ?? '');
  if (!m) return null;
  try {
    const part = m[1].split('.')[1];
    if (!part) return null;
    const payload = JSON.parse(Buffer.from(part, 'base64url').toString('utf8')) as { imp?: unknown } | null;
    return payload && typeof payload.imp === 'string' && payload.imp ? payload.imp : null;
  } catch {
    return null;
  }
}

/**
 * Pure rule, kept apart from the JWT guard (S-B edits that file for `aud`): an `imp` token may only read. Safe to run
 * on a token the JWT guard has not looked at yet, because it only ever restricts.
 */
export function assertImpersonationReadOnly(request: {
  method?: string;
  headers?: Record<string, string | string[] | undefined>;
  user?: { permissions?: Record<string, { level: string; limit: number | null }> };
}): void {
  const header = request.headers?.authorization;
  const imp = impersonatorOf(Array.isArray(header) ? header[0] : header);
  if (!imp) return;
  const method = (request.method ?? 'GET').toUpperCase();
  if (method !== 'GET' && method !== 'HEAD' && method !== 'OPTIONS') {
    throw apiError(403, 'READ_ONLY_SESSION', 'This support view is read-only');
  }
  // Every permission at VIEW at most (when the user is already attached to the request).
  const perms = request.user?.permissions;
  if (perms) {
    for (const k of Object.keys(perms)) {
      if (perms[k].level !== 'NONE') perms[k] = { level: 'VIEW', limit: null };
    }
  }
}

/** Global guard registered by DiagnosticsModule. */
@Injectable()
export class ImpersonationReadOnlyGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    assertImpersonationReadOnly(context.switchToHttp().getRequest());
    return true;
  }
}
