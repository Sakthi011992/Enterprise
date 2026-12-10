import { Global, Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { ImpersonationReadOnlyGuard } from '../../common/guards/imp-readonly.guard';
import { ChecksService } from './checks.service';
import { ClientEventsRateLimiter, ClientEventsService } from './client-events.service';
import { ConsentService } from './consent.service';
import { DiagnosticsController } from './diagnostics.controller';
import { DiagnosticsJobs } from './diagnostics.jobs';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DiagnosticsService } from './diagnostics.service';
import { HealthService } from './health.service';
import { MetricsController } from './metrics.controller';
import { RetentionService } from './retention.service';
import { WorkerHeartbeats } from './worker-heartbeats';

/**
 * Global so print, payments, WhatsApp, channel sync and the exception filter can `@Optional()` inject
 * `DiagnosticsService` and call `record` without importing this module.
 */
@Global()
@Module({
  controllers: [DiagnosticsController, MetricsController],
  providers: [
    DiagnosticsRepository,
    DiagnosticsService,
    ConsentService,
    HealthService,
    ChecksService,
    ClientEventsService,
    ClientEventsRateLimiter,
    RetentionService,
    DiagnosticsJobs,
    WorkerHeartbeats,
    // Support "view as tenant" tokens (claim `imp`) may only read.
    { provide: APP_GUARD, useClass: ImpersonationReadOnlyGuard },
  ],
  exports: [DiagnosticsService, DiagnosticsRepository, ConsentService, HealthService, WorkerHeartbeats],
})
export class DiagnosticsModule {}
