/**
 * Fakes for the own-ordering specs: an in-memory OnlinePublicRepository that applies the same filters as the real
 * one (active, not deleted, `DELIVERY` channel, outlet-scoped rows), and a seeded menu. Not a spec file; it uses no
 * jest API so the production build can compile it.
 */
import { Prisma } from '@prisma/client';
import { CatalogueProductRow } from './online-menu';

export const D = (v: string | number): Prisma.Decimal => new Prisma.Decimal(v);

export const OUTLET = {
  id: 'o1',
  tenantId: 't1',
  name: 'Pegs & Bottles',
  code: 'MAIN',
  address: '12 Race Course Rd, Coimbatore',
  phone: '+914222000000',
  timezone: 'Asia/Kolkata',
};

/** Saturday 5 Dec 2026, 19:00 in Kolkata. */
export const NOW = new Date('2026-12-05T13:30:00.000Z');
/** Sunday 6 Dec 2026, 02:00 in Kolkata: outside 11:00-23:30. */
export const NIGHT = new Date('2026-12-05T20:30:00.000Z');

export const GST5 = { rate: D(5), isLiquor: false };
export const LIQUOR = { rate: D(20), isLiquor: true };
const MAINS = { id: 'c-mains', name: 'Mains', sortOrder: 1, taxClass: GST5 };
const STARTERS = { id: 'c-starters', name: 'Starters', sortOrder: 0, taxClass: GST5 };
const BAR = { id: 'c-bar', name: 'Spirits', sortOrder: 5, taxClass: LIQUOR };

export interface FakeProduct {
  row: CatalogueProductRow;
  channels: string[];
}

function product(over: Omit<Partial<CatalogueProductRow>, 'price'> & { id: string; name: string; price: string }, channels = ['POS', 'QR', 'DELIVERY']): FakeProduct {
  return {
    channels,
    row: {
      description: null,
      imageUrl: null,
      primaryImagePath: null,
      foodType: 'VEG',
      sortOrder: 0,
      taxPercentage: null,
      taxClass: null,
      category: MAINS,
      variants: [],
      modifierGroups: [],
      ...over,
      price: D(over.price),
    },
  };
}

export function seedProducts(): FakeProduct[] {
  return [
    product({ id: 'biryani', name: 'Chicken Biryani', price: '380', foodType: 'NON_VEG', imageUrl: '/demo-images/chicken-biryani.jpg' }),
    product({ id: 'pbm', name: 'Paneer Butter Masala', price: '340' }),
    product({ id: 'peanuts', name: 'Masala Peanuts', price: '150', category: STARTERS }),
    product({ id: 'wings', name: 'Chicken Wings', price: '320', category: STARTERS, foodType: 'NON_VEG' }), // 86'd in the outlet rows
    product({ id: 'brownie', name: 'Chocolate Brownie', price: '180', foodType: 'EGG' }), // unlisted at the outlet
    product({ id: 'tikka', name: 'Paneer Tikka', price: '290', category: STARTERS }), // unlisted on the channel
    product({ id: 'whisky', name: 'Single Malt', price: '650', category: BAR }), // liquor by category
    product({ id: 'beer', name: 'Lager', price: '300', taxClass: LIQUOR }), // liquor by its own class
    product({ id: 'combo-pos', name: 'POS only', price: '100' }, ['POS']), // not on DELIVERY
    product({
      id: 'dosa',
      name: 'Dosa',
      price: '100',
      variants: [
        { id: 'dosa-s', name: 'Plain', price: D(100), isDefault: true },
        { id: 'dosa-l', name: 'Masala', price: D(140), isDefault: false },
      ],
      modifierGroups: [
        { id: 'g-extra', name: 'Extras', minSelect: 0, maxSelect: 2, showOn: ['POS', 'DELIVERY'], options: [{ id: 'ex-cheese', name: 'Cheese', priceDelta: D(30) }, { id: 'ex-ghee', name: 'Ghee', priceDelta: D(20) }] },
        { id: 'g-pos', name: 'POS only group', minSelect: 0, maxSelect: 1, showOn: ['POS'], options: [{ id: 'ex-x', name: 'X', priceDelta: D(5) }] },
      ],
    }),
    product({
      id: 'thali',
      name: 'Thali',
      price: '250',
      modifierGroups: [
        { id: 'g-rice', name: 'Rice', minSelect: 1, maxSelect: 1, showOn: ['DELIVERY'], options: [{ id: 'rice-w', name: 'White', priceDelta: D(0) }, { id: 'rice-j', name: 'Jeera', priceDelta: D(15) }] },
      ],
    }),
  ];
}

export function ownChannel(over: Record<string, unknown> = {}): any {
  return {
    id: 'ch-own',
    tenantId: 't1',
    outletId: 'o1',
    kind: 'OWN',
    enabled: true,
    priceMarkupPercent: D(0),
    priceRounding: 'NONE',
    hours: [0, 1, 2, 3, 4, 5, 6].map((day) => ({ day, open: '11:00', close: '23:30' })),
    pausedUntil: null,
    pickupEnabled: true,
    deliveryEnabled: true,
    deliveryPincodes: ['641002', '641004'],
    deliveryFee: D(40),
    freeDeliveryAbove: D(1000),
    minOrder: D(200),
    packagingCharge: D(20),
    prepMinutes: 20,
    deliveryMinutes: 30,
    scheduleDays: 0,
    ...over,
  };
}

export class FakeOnlineRepo {
  products = seedProducts();
  channel: any = ownChannel();
  productOutlets = [
    { productId: 'wings', price: null as Prisma.Decimal | null, listed: true, is86: true },
    { productId: 'brownie', price: null as Prisma.Decimal | null, listed: false, is86: false },
  ];
  variantPrices: { variantId: string; price: Prisma.Decimal }[] = [];
  channelItems: { productId: string; variantId: string; price: Prisma.Decimal | null; listed: boolean }[] = [{ productId: 'tikka', variantId: '', price: null, listed: false }];
  globalRate: Prisma.Decimal | null = null;
  outlet = { ...OUTLET };
  orders: any[] = [];
  events: any[] = [];
  consentGranted: string[] = [];
  counter = 0;

  transaction<T>(fn: (tx: any) => Promise<T>): Promise<T> {
    return fn({});
  }

  async findOutletByCode(code: string) {
    return code === this.outlet.code ? this.outlet : null;
  }
  async findOutlet(id: string) {
    return id === this.outlet.id ? this.outlet : null;
  }
  async findOwnChannel(outletId: string) {
    return outletId === this.outlet.id ? this.channel : null;
  }
  async globalTaxRate() {
    return this.globalRate;
  }
  async catalogueData(outletId: string, channelId: string, productIds?: string[]) {
    const products = this.products
      .filter((p) => p.channels.includes('DELIVERY') && (!productIds || productIds.includes(p.row.id)))
      .map((p) => p.row);
    return { products, productOutlets: this.productOutlets, variantPrices: this.variantPrices, channelItems: this.channelItems };
  }
  async nextSequence() {
    this.counter += 1;
    return this.counter;
  }
  async createOrder(_tx: unknown, data: any) {
    const order = {
      id: `on${this.orders.length + 1}`,
      createdAt: NOW,
      updatedAt: NOW,
      readyBy: null,
      riderName: null,
      riderPhone: null,
      cancelledBy: null,
      cancelReason: null,
      cancelledAt: null,
      ...data,
    };
    this.orders.push(order);
    return order;
  }
  async addEvent(_tx: unknown, data: any) {
    this.events.push({ ...data, createdAt: NOW });
  }
  async grantWhatsappConsent(_tx: unknown, customerId: string) {
    this.consentGranted.push(customerId);
  }
  async findByPublicToken(token: string) {
    const o = this.orders.find((x) => x.publicToken === token);
    return o ? { ...o, events: this.events.filter((e) => e.onlineOrderId === o.id) } : null;
  }
  async cancelByCustomer(_tx: unknown, id: string, at: Date) {
    const o = this.orders.find((x) => x.id === id);
    if (!o || o.status !== 'PLACED') return 0;
    Object.assign(o, { status: 'CANCELLED', cancelledAt: at, cancelledBy: 'CUSTOMER' });
    return 1;
  }
}

export async function codeOf(p: Promise<unknown>) {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details };
  }
  throw new Error('expected the call to fail');
}
