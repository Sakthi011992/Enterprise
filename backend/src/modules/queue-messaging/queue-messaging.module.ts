import { Module } from '@nestjs/common';
import { QueueMessagingService } from './queue-messaging.service';

/** PLANNER STUB: Q-C owns this module and adds providers, the sender job and the webhook. */
@Module({
  providers: [QueueMessagingService],
  exports: [QueueMessagingService],
})
export class QueueMessagingModule {}
