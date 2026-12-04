import { Module } from '@nestjs/common';
import { HrConfigModule } from '../hr-config/hr-config.module';
import { QueueMessagingModule } from '../queue-messaging/queue-messaging.module';
import { HrSupportRepository } from './hr-support.repository';
import { LeaveController } from './leave/leave.controller';
import { LeaveRepository } from './leave/leave.repository';
import { LeaveService } from './leave/leave.service';
import { MeController } from './me/me.controller';
import { MeRepository } from './me/me.repository';
import { MeService } from './me/me.service';
import { RosterController } from './roster/roster.controller';
import { RosterRepository } from './roster/roster.repository';
import { RosterService } from './roster/roster.service';
import { ShiftViewService } from './roster/shift-view.service';
import { CatalogService } from './staff/catalog.service';
import { StaffController } from './staff/staff.controller';
import { StaffRepository } from './staff/staff.repository';
import { StaffService } from './staff/staff.service';
import { SwapsController } from './swaps/swaps.controller';
import { SwapsRepository } from './swaps/swaps.repository';
import { SwapsService } from './swaps/swaps.service';

/**
 * Staff & HR, part 1 (Phase 8 H-B): staff profiles, stations, shift templates, roster, leave, swaps and the
 * `/hr/me` self-service endpoints.
 *
 * Register it after HrConfigModule in AppModule: `/hr/config` is a literal path and no controller here declares
 * `GET /hr/:id`, so `/hr/config`, `/hr/me/**` and H-C's `/hr/clock|attendance|tips|payroll` never collide.
 *
 * Exports for H-C (attendance, tips, payroll import this module; this module never imports theirs):
 * StaffService (`profileForUser`, `profilesByOutlet`), RosterRepository (`shiftsBetween`), LeaveRepository
 * (`approvedBetween`), plus LeaveService and ShiftViewService.
 */
@Module({
  imports: [HrConfigModule, QueueMessagingModule],
  controllers: [StaffController, RosterController, LeaveController, SwapsController, MeController],
  providers: [
    HrSupportRepository,
    StaffRepository,
    StaffService,
    CatalogService,
    RosterRepository,
    ShiftViewService,
    RosterService,
    LeaveRepository,
    LeaveService,
    SwapsRepository,
    SwapsService,
    MeRepository,
    MeService,
  ],
  exports: [StaffService, RosterRepository, LeaveRepository, LeaveService, ShiftViewService, HrSupportRepository],
})
export class HrModule {}
