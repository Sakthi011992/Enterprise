import { Global, Module } from '@nestjs/common';
import { AlertRepository } from './alert.repository';
import { AlertService } from './alert.service';

/** Global so any workstream can `@Optional()` inject `AlertService` and call `raise`. */
@Global()
@Module({
  providers: [AlertRepository, AlertService],
  exports: [AlertService],
})
export class AlertsModule {}
