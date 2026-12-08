import { Injectable } from '@nestjs/common';
import { ChannelProvider } from '@prisma/client';
import { ChannelProviderDriver } from './channel-provider';
import { MockChannelProvider } from './mock.provider';
import { UrbanPiperProvider } from './urbanpiper.provider';

/** Picks the driver for a channel's provider. `NONE` (own ordering) has no driver. */
@Injectable()
export class ProviderRegistry {
  private readonly drivers: Record<'URBANPIPER' | 'MOCK', ChannelProviderDriver> = {
    URBANPIPER: new UrbanPiperProvider(),
    MOCK: new MockChannelProvider(),
  };

  driverFor(provider: ChannelProvider): ChannelProviderDriver | null {
    return provider === 'URBANPIPER' || provider === 'MOCK' ? this.drivers[provider] : null;
  }
}
