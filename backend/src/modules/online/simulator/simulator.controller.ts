import { Body, Controller, HttpCode, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { SimulateOrderDto, SimulateStatusDto } from './dto/simulator.dto';
import { SimulatorService } from './simulator.service';

@ApiTags('online-simulator')
@ApiBearerAuth()
@Controller('online/simulate')
export class SimulatorController {
  constructor(private readonly simulator: SimulatorService) {}

  @Can('online.manage', 'EDIT')
  @Post('order')
  @HttpCode(200)
  @ApiOperation({ summary: 'Simulate an aggregator order on a Mock channel (403 SIMULATOR_DISABLED otherwise)' })
  order(@Body() dto: SimulateOrderDto, @CurrentUser() auth: AuthUser) {
    return this.simulator.simulateOrder(dto, auth);
  }

  @Can('online.manage', 'EDIT')
  @Post('status')
  @HttpCode(200)
  @ApiOperation({ summary: 'Simulate a platform status and/or rider update for an order of a Mock channel' })
  status(@Body() dto: SimulateStatusDto, @CurrentUser() auth: AuthUser) {
    return this.simulator.simulateStatus(dto, auth);
  }
}
