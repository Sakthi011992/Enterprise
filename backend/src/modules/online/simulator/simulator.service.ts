import { Injectable } from '@nestjs/common';
import { OnlineChannel } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { ChannelMenuItem, ChannelMenuService } from '../menu/channel-menu.service';
import { itemRef } from '../online-math';
import { OnlineWebhookService } from '../webhooks/online-webhook.service';
import { SimulateOrderDto, SimulateStatusDto } from './dto/simulator.dto';
import { SimulatorRepository } from './simulator.repository';

const DEFAULT_PACKAGING = 30;
const DEFAULT_MERCHANT_DISCOUNT = 50;
const DEFAULT_INSTRUCTIONS = 'less spicy';

const digits = (n: number): string => String(Math.floor(Math.random() * 10 ** n)).padStart(n, '0');
const refOf = (i: ChannelMenuItem): string => itemRef(i.productId, i.variantId);

/**
 * The simulator (PLAN 2.4): builds UrbanPiper-shaped payloads and feeds them to the same webhook code a real
 * UrbanPiper call reaches. Only for channels on the MOCK provider (403 SIMULATOR_DISABLED otherwise), so a live
 * restaurant cannot inject orders.
 */
@Injectable()
export class SimulatorService {
  constructor(
    private repo: SimulatorRepository,
    private webhooks: OnlineWebhookService,
    private menu: ChannelMenuService,
  ) {}

  async simulateOrder(dto: SimulateOrderDto, auth: AuthUser): Promise<{ onlineOrderId: string; displayNumber: string; needsAttention: boolean; duplicate: boolean }> {
    const channel = await this.repo.findChannel(dto.channelId, auth.outletId);
    if (!channel) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Online channel not found');
    this.assertMock(channel);

    const menu = await this.menu.getMenu(channel.id, auth);
    const priced = new Map(menu.items.map((i) => [refOf(i), i]));
    const items = dto.items ?? this.defaultBasket(menu.items.filter((i) => i.listed));
    if (items.length === 0) throw apiError(400, 'SIMULATOR_NO_ITEMS', 'The channel menu has no listed items to simulate with');

    const platform = channel.kind === 'ZOMATO' ? 'zomato' : 'swiggy';
    const storeRef = channel.storeRefId ?? (await this.repo.outletCode(channel.outletId))?.code ?? '';
    const body = {
      customer: {
        name: 'Simulated Customer',
        phone: '+919800000000',
        address: { line_1: '12 Race Course Road', line_2: 'Near the park', landmark: 'Opp. temple', city: 'Coimbatore', pin: '641002', latitude: 11.0, longitude: 76.97 },
      },
      order: {
        details: {
          id: `SIM${Date.now()}${digits(3)}`,
          channel: platform,
          order_type: 'delivery',
          instructions: dto.instructions ?? DEFAULT_INSTRUCTIONS,
          charges: [{ title: 'Packaging', value: dto.packaging ?? DEFAULT_PACKAGING }],
          ext_platforms: [
            {
              name: platform,
              id: digits(8),
              kind: platform,
              delivery_type: (dto.deliveredBy ?? 'PARTNER') === 'PARTNER' ? 'partner' : 'self',
              extras: { order_otp: digits(4) },
              discounts: [{ is_merchant_discount: true, value: dto.merchantDiscount ?? DEFAULT_MERCHANT_DISCOUNT }],
            },
          ],
        },
        items: items.map((it) => {
          const known = priced.get(it.ref);
          const price = (it as { price?: number }).price ?? (known ? Number(known.channelPrice) : 100);
          return { merchant_id: it.ref, title: known?.name ?? 'Unknown item', quantity: it.qty, price, total: price * it.qty };
        }),
        payment: [{ option: 'payment_online', amount: 0 }],
        store: { id: 1, merchant_ref_id: storeRef },
      },
    };

    const res = await this.webhooks.ingestOrder(auth.tenantId, body, { providers: ['MOCK'], channel });
    if (res.status === 'IGNORED') throw apiError(400, 'SIMULATION_FAILED', `The simulated order was not accepted (${res.reason})`);
    return { onlineOrderId: res.onlineOrderId, displayNumber: res.displayNumber, needsAttention: res.needsAttention, duplicate: res.status === 'DUPLICATE' };
  }

  /** A platform status and/or a rider update for an order of a MOCK channel, through the real webhook handler. */
  async simulateStatus(dto: SimulateStatusDto, auth: AuthUser): Promise<{ applied: ('rider' | 'status')[] }> {
    if (!dto.status && !dto.riderStatus && !dto.riderName) {
      throw apiError(400, 'SIMULATOR_NOTHING_TO_DO', 'Send a status, a riderStatus or a riderName');
    }
    const order = await this.repo.findOrder(dto.onlineOrderId, auth.outletId);
    if (!order || order.kind === 'OWN') throw apiError(404, 'ORDER_NOT_FOUND', 'Online order not found');
    const channel = await this.repo.findChannelById(order.channelId);
    if (!channel) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Online channel not found');
    this.assertMock(channel);

    const applied: ('rider' | 'status')[] = [];
    const opts = { providers: ['MOCK' as const], channel };
    if (dto.riderStatus || dto.riderName) {
      await this.webhooks.handle(auth.tenantId, {
        order_id: order.externalId,
        delivery_info: {
          current_state: dto.riderStatus ?? 'assigned',
          delivery_person_details: { name: dto.riderName ?? 'Ravi', phone: '9800000010' },
        },
      }, opts);
      applied.push('rider');
    }
    if (dto.status) {
      await this.webhooks.handle(auth.tenantId, {
        order_id: order.externalId,
        new_state: dto.status,
        prev_state: order.status,
        store_id: channel.storeRefId,
        additional_info: {},
      }, opts);
      applied.push('status');
    }
    return { applied };
  }

  private assertMock(channel: OnlineChannel): void {
    if (channel.provider !== 'MOCK') {
      throw apiError(403, 'SIMULATOR_DISABLED', 'The simulator only works on channels that use the Mock provider');
    }
  }

  /** The exit-test basket: 2 x Chicken Biryani + 1 x Paneer Butter Masala, else the first two listed items. */
  private defaultBasket(listed: ChannelMenuItem[]): { ref: string; qty: number }[] {
    const named = (name: string) => listed.find((i) => i.name.toLowerCase() === name);
    const biryani = named('chicken biryani');
    const pbm = named('paneer butter masala');
    if (biryani && pbm) return [{ ref: refOf(biryani), qty: 2 }, { ref: refOf(pbm), qty: 1 }];
    return listed.slice(0, 2).map((i, n) => ({ ref: refOf(i), qty: n === 0 ? 2 : 1 }));
  }
}
