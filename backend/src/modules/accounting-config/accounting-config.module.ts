import { Module } from '@nestjs/common';
import { AccountingConfigController } from './accounting-config.controller';
import { AccountingConfigRepository } from './accounting-config.repository';
import { AccountingConfigService } from './accounting-config.service';
import { AccountingSetupService } from './accounting-setup.service';

@Module({
  controllers: [AccountingConfigController],
  providers: [AccountingConfigService, AccountingConfigRepository, AccountingSetupService],
  exports: [AccountingConfigService, AccountingSetupService],
})
export class AccountingConfigModule {}
