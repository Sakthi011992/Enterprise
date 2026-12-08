import { CanActivate, ExecutionContext, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { apiError } from '../../../common/filters/api-error';
import { PlatformConfig } from '../platform-config';
import { PlatformRoleName, PlatformUserCtx } from '../platform.constants';
import { ipAllowed } from './ip-allow';
import { PLATFORM_ROLES_KEY } from './platform.decorators';
import { PlatformAuthRepository } from './platform-auth.repository';
import { PlatformTokenService } from './platform-token.service';

/**
 * Guards every `/platform/**` route except sign-in. Requires a Bearer token with aud `platform` (tenant tokens use another
 * key and have no such audience, so they fail here), an active platform user and an allowed IP, then applies
 * `@PlatformRoles(...)`: 403 PLATFORM_FORBIDDEN. Sets `req.platformUser = { id, email, role }`.
 * Controllers pair it with `@Public()` so the tenant JWT guard and the entitlement guard skip them.
 */
@Injectable()
export class PlatformAuthGuard implements CanActivate {
  constructor(
    private reflector: Reflector,
    private tokens: PlatformTokenService,
    private users: PlatformAuthRepository,
    private config: PlatformConfig,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    if (!ipAllowed(req.ip, this.config.allowedIps())) {
      throw apiError(403, 'IP_NOT_ALLOWED', 'Platform access is not allowed from this network');
    }

    const header: string | undefined = req.headers?.authorization;
    const token = header && header.toLowerCase().startsWith('bearer ') ? header.slice(7).trim() : '';
    if (!token) throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');

    let claims;
    try {
      claims = await this.tokens.verifyAccess(token);
    } catch {
      throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');
    }

    const user = await this.users.findUserById(claims.sub);
    if (!user || !user.isActive) throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');

    const required = this.reflector.getAllAndOverride<PlatformRoleName[] | undefined>(PLATFORM_ROLES_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);
    // The live role wins over the claim, so a demotion takes effect at once.
    if (required && required.length > 0 && !required.includes(user.role)) {
      throw apiError(403, 'PLATFORM_FORBIDDEN', 'Your platform role cannot do this', { required });
    }

    const ctx: PlatformUserCtx = { id: user.id, email: user.email, role: user.role };
    req.platformUser = ctx;
    return true;
  }
}
