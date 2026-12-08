import { Controller, Get } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { EntitlementsService } from './entitlements.service';

@ApiTags('entitlements')
@ApiBearerAuth()
@Controller('entitlements')
export class EntitlementsController {
  constructor(private readonly svc: EntitlementsService) {}

  @Get()
  @ApiOperation({ summary: 'What the signed-in tenant may use at the current outlet (any signed-in user)' })
  get(@CurrentUser() auth: AuthUser) {
    return this.svc.forUser(auth);
  }
}
