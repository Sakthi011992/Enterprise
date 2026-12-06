import { Module } from '@nestjs/common';
import { HrConfigController } from './hr-config.controller';
import { HrConfigRepository } from './hr-config.repository';
import { HrConfigService } from './hr-config.service';

@Module({
  controllers: [HrConfigController],
  providers: [HrConfigService, HrConfigRepository],
  exports: [HrConfigService],
})
export class HrConfigModule {}
