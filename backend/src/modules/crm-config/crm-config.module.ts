import { Module } from '@nestjs/common';
import { CrmConfigController } from './crm-config.controller';
import { CrmConfigRepository } from './crm-config.repository';
import { CrmConfigService } from './crm-config.service';

@Module({
  controllers: [CrmConfigController],
  providers: [CrmConfigService, CrmConfigRepository],
  exports: [CrmConfigService],
})
export class CrmConfigModule {}
