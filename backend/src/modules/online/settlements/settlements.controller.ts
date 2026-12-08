import { Body, Controller, Get, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { CreateSettlementDto, ListSettlementsQuery, SettlementPeriodDto, UpdateSettlementDto, VoidSettlementDto } from './dto/settlement.dto';
import { SettlementsService } from './settlements.service';

/** Aggregator settlements (docs/phase-10/PLAN.md 2.6): the platform's payout statement against our orders. */
@ApiTags('online-settlements')
@ApiBearerAuth()
@Can('online.settlements', 'VIEW')
@Controller('online/settlements')
export class SettlementsController {
  constructor(private readonly settlements: SettlementsService) {}

  @Get()
  @ApiOperation({ summary: 'Settlements of the outlet, optionally by channel and status' })
  list(@Query() q: ListSettlementsQuery, @CurrentUser() auth: AuthUser) {
    return this.settlements.list(auth, q);
  }

  // Declared before ':id' so "preview" is never read as an id.
  @Post('preview')
  @Can('online.settlements', 'EDIT')
  @ApiOperation({ summary: 'Completed orders of a channel and period, with the amount the platform owes' })
  preview(@Body() dto: SettlementPeriodDto, @CurrentUser() auth: AuthUser) {
    return this.settlements.preview(auth, dto);
  }

  @Get(':id')
  @ApiOperation({ summary: 'One settlement with the orders of its period' })
  get(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.settlements.get(auth, id);
  }

  @Post()
  @Can('online.settlements', 'EDIT')
  @ApiOperation({ summary: 'Create a DRAFT. 409 SETTLEMENT_OVERLAP when the period clashes with a live settlement' })
  create(@Body() dto: CreateSettlementDto, @CurrentUser() auth: AuthUser) {
    return this.settlements.create(auth, dto);
  }

  @Patch(':id')
  @Can('online.settlements', 'EDIT')
  @ApiOperation({ summary: 'Change a DRAFT (figures are recomputed)' })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateSettlementDto, @CurrentUser() auth: AuthUser) {
    return this.settlements.update(auth, id, dto);
  }

  @Post(':id/post')
  @Can('online.settlements', 'EDIT')
  @ApiOperation({ summary: 'Post the journal (a difference goes to Suspense)' })
  post(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.settlements.post(auth, id);
  }

  @Post(':id/void')
  @Can('online.settlements', 'EDIT')
  @ApiOperation({ summary: 'Void a draft or posted settlement (a posted journal is reversed)' })
  voidSettlement(@Param('id', ParseUUIDPipe) id: string, @Body() dto: VoidSettlementDto, @CurrentUser() auth: AuthUser) {
    return this.settlements.voidSettlement(auth, id, dto.reason);
  }
}
