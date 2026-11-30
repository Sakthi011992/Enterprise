import { Module } from '@nestjs/common';
import { QueueConfigController } from './queue-config.controller';
import { QueueConfigRepository } from './queue-config.repository';
import { QueueConfigService } from './queue-config.service';

@Module({
  controllers: [QueueConfigController],
  providers: [QueueConfigService, QueueConfigRepository],
  exports: [QueueConfigService],
})
export class QueueConfigModule {}
