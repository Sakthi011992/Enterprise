import { Module } from '@nestjs/common';
import { NotificationsModule } from '../notifications/notifications.module';
import { OrdersModule } from '../orders/orders.module';
import { QueueMessagingModule } from '../queue-messaging/queue-messaging.module';
import { ReservationConfigModule } from '../reservation-config/reservation-config.module';
import { ReservationHooksModule } from './reservation-hooks';
import { ReservationRateLimiter } from './reservation-rate-limiter';
import { ReservationsJobsService } from './reservations-jobs.service';
import { ReservationsPublicController } from './reservations-public.controller';
import { ReservationsPublicService } from './reservations-public.service';
import { OrderReservationDepositController, ReservationsController } from './reservations.controller';
import { ReservationsRepository } from './reservations.repository';
import { ReservationsService } from './reservations.service';

/**
 * Reservations (Phase 6 R-C). Payments, the queue and the WhatsApp inbound handler reach it only through the
 * global ReservationHooks (bound by ReservationsService), so none of them imports this module.
 * Register it after ReservationConfigModule in AppModule: `reservations/config` must match before any `:id` route
 * (and this controller has no `GET :id` anyway). QueueHooks, GuestNotificationsService, RealtimeService and
 * CrmHooks (optional, from the CRM module) are global or optional.
 */
@Module({
  imports: [ReservationHooksModule, ReservationConfigModule, QueueMessagingModule, OrdersModule, NotificationsModule],
  controllers: [ReservationsController, OrderReservationDepositController, ReservationsPublicController],
  providers: [ReservationsRepository, ReservationsService, ReservationsPublicService, ReservationsJobsService, ReservationRateLimiter],
  exports: [ReservationsService],
})
export class ReservationsModule {}
