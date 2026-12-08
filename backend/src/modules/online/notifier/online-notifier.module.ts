import { Module } from '@nestjs/common';
import { OnlineMessagesRepository } from './online-messages.repository';
import { OnlineMessenger } from './online-messenger.service';
import { OnlineNotifierService } from './online-notifier.service';

/** Own-ordering WhatsApp messages: the notifier bound into the global OnlineHooks, and the messenger the OTP flow uses. */
@Module({
  providers: [OnlineMessagesRepository, OnlineMessenger, OnlineNotifierService],
  exports: [OnlineMessenger],
})
export class OnlineNotifierModule {}
