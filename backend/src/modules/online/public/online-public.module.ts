import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { NotificationsModule } from '../../notifications/notifications.module';
import { OnlineNotifierModule } from '../notifier/online-notifier.module';
import { OnlineOtpStore } from './online-otp.store';
import { OnlinePublicController } from './online-public.controller';
import { OnlinePublicRepository } from './online-public.repository';
import { OnlinePublicService } from './online-public.service';
import { OnlineRateLimiter } from './online-rate-limiter';
import { OnlineTokenService } from './online-token.service';

/**
 * Public own online ordering (Phase 10 N-E). OnlineHooks, CrmHooks (optional), RealtimeService, PrismaService and
 * DocumentNumberRepository come from global modules.
 */
@Module({
  imports: [JwtModule.register({}), NotificationsModule, OnlineNotifierModule],
  controllers: [OnlinePublicController],
  providers: [OnlinePublicRepository, OnlinePublicService, OnlineRateLimiter, OnlineOtpStore, OnlineTokenService],
})
export class OnlinePublicModule {}
