import { Body, Controller, Get, Headers, HttpCode, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { PlatformUserCtx, TRUST_HEADER } from '../platform.constants';
import { CreatePlatformUserDto, PlatformLoginDto, PlatformRefreshDto, PlatformVerifyDto } from './dto/platform-auth.dto';
import { CurrentPlatformUser, PlatformRoles } from './platform.decorators';
import { PlatformAuthGuard } from './platform-auth.guard';
import { ClientInfo, PlatformAuthService } from './platform-auth.service';
import { AuthRateLimit } from '../../../common/security/rate-limit';

const clientOf = (req: { ip?: string; headers?: Record<string, string | string[] | undefined> }): ClientInfo => ({
  ip: req.ip,
  userAgent: typeof req.headers?.['user-agent'] === 'string' ? (req.headers['user-agent'] as string) : undefined,
});

/** Sign-in routes: public, no platform token needed (the IP allowlist still applies inside the service). */
@ApiTags('platform-auth')
@Public()
@Controller('platform/auth')
export class PlatformAuthController {
  constructor(private readonly auth: PlatformAuthService) {}

  @AuthRateLimit()
  @Post('login')
  @HttpCode(200)
  @ApiOperation({ summary: 'Step 1: e-mail + password. Returns a challenge (TOTP_REQUIRED / TOTP_ENROL) or tokens with a valid X-Platform-Trust header' })
  login(@Body() dto: PlatformLoginDto, @Headers(TRUST_HEADER) trust: string | undefined, @Req() req: any) {
    return this.auth.login(dto.email, dto.password, trust, clientOf(req));
  }

  @AuthRateLimit()
  @Post('verify')
  @HttpCode(200)
  @ApiOperation({ summary: 'Step 2: the 6-digit authenticator code' })
  verify(@Body() dto: PlatformVerifyDto, @Req() req: any) {
    return this.auth.verify(dto.challenge, dto.code, dto.trustBrowser === true, clientOf(req));
  }

  @Post('refresh')
  @HttpCode(200)
  refresh(@Body() dto: PlatformRefreshDto, @Req() req: any) {
    return this.auth.refresh(dto.refreshToken, clientOf(req));
  }

  @Post('logout')
  @HttpCode(200)
  @UseGuards(PlatformAuthGuard)
  @ApiBearerAuth()
  logout(@CurrentPlatformUser() user: PlatformUserCtx, @Headers(TRUST_HEADER) trust: string | undefined, @Req() req: any) {
    return this.auth.logout(user.id, trust, clientOf(req));
  }
}

@ApiTags('platform-auth')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform')
export class PlatformUsersController {
  constructor(private readonly auth: PlatformAuthService) {}

  @Get('me')
  me(@CurrentPlatformUser() user: PlatformUserCtx) {
    return this.auth.me(user.id);
  }

  @Get('users')
  listUsers() {
    return this.auth.listUsers();
  }

  @Post('users')
  @PlatformRoles('SUPER_ADMIN')
  create(@Body() dto: CreatePlatformUserDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.auth.createUser(dto, user.id, clientOf(req));
  }

  @Post('users/:id/reset-2fa')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  reset2fa(@Param('id') id: string, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.auth.reset2fa(id, user.id, clientOf(req));
  }
}
