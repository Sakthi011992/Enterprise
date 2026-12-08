import { createParamDecorator, ExecutionContext, SetMetadata } from '@nestjs/common';
import type { PlatformRoleName, PlatformUserCtx } from '../platform.constants';

export const PLATFORM_ROLES_KEY = 'platformRoles';

/** Limits a platform route (or controller) to these roles. Others get 403 PLATFORM_FORBIDDEN. No decorator = any platform user. */
export const PlatformRoles = (...roles: PlatformRoleName[]) => SetMetadata(PLATFORM_ROLES_KEY, roles);

/** The signed-in platform user (`req.platformUser`, set by PlatformAuthGuard). */
export const CurrentPlatformUser = createParamDecorator(
  (data: keyof PlatformUserCtx | undefined, ctx: ExecutionContext): PlatformUserCtx | string | undefined => {
    const user = ctx.switchToHttp().getRequest().platformUser as PlatformUserCtx | undefined;
    return data ? user?.[data] : user;
  },
);
