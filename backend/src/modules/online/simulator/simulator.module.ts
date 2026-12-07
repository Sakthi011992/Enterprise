import { Module } from '@nestjs/common';
import { MenuModule } from '../menu/menu.module';
import { WebhooksModule } from '../webhooks/webhooks.module';
import { SimulatorController } from './simulator.controller';
import { SimulatorRepository } from './simulator.repository';
import { SimulatorService } from './simulator.service';

/** Order and status simulator for Mock channels (PLAN 2.4). */
@Module({
  imports: [WebhooksModule, MenuModule],
  controllers: [SimulatorController],
  providers: [SimulatorRepository, SimulatorService],
})
export class SimulatorModule {}
