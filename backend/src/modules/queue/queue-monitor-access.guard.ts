import { ExecutionContext, Injectable } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { apiError } from '../../common/filters/api-error';
import { PermissionsService } from '../personas/permissions.service';

/**
 * Guard of GET /queue/monitor, which is @Public (the global JWT guard skips it) and accepts either:
 *  - an `X-Device-Key` header: passes here, QueueMonitorService authenticates the device (TV or KIOSK); or
 *  - a normal staff JWT with `guests.queue` VIEW.
 */
@Injectable()
export class QueueMonitorAccessGuard extends AuthGuard('jwt') {
  constructor(private permissions: PermissionsService) {
    super();
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    if (req.headers?.['x-device-key']) return true;
    await super.canActivate(context); // 401 without a valid JWT; sets request.user and the tenant context
    if (!this.permissions.check(req.user, 'guests.queue', 'VIEW')) {
      throw apiError(403, 'PERMISSION_DENIED', 'You do not have permission to do this', {
        permission: 'guests.queue',
        required: 'VIEW',
      });
    }
    return true;
  }
}
