import { Module } from '@nestjs/common';
import { ReservationConfigController } from './reservation-config.controller';
import { ReservationConfigRepository } from './reservation-config.repository';
import { ReservationConfigService } from './reservation-config.service';

@Module({
  controllers: [ReservationConfigController],
  providers: [ReservationConfigService, ReservationConfigRepository],
  exports: [ReservationConfigService],
})
export class ReservationConfigModule {}
