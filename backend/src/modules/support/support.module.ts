import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ActionsService } from './actions.service';
import { ConsoleService } from './console.service';
import { IncidentsService } from './incidents.service';
import { PlatformSupportController } from './platform-support.controller';
import { SessionsService } from './sessions.service';
import { SupportController } from './support.controller';
import { SupportRepository } from './support.repository';
import { TicketsService } from './tickets.service';

/**
 * Tickets, live sessions, platform support console and the incident job. Uses the global DiagnosticsModule,
 * AlertsModule, PlatformModule (guard, audit), EntitlementsModule and RealtimeModule.
 */
@Module({
  imports: [JwtModule.register({})],
  controllers: [SupportController, PlatformSupportController],
  providers: [SupportRepository, TicketsService, SessionsService, ActionsService, ConsoleService, IncidentsService],
  exports: [TicketsService, SessionsService],
})
export class SupportModule {}
