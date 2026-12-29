import { OnlineOrder } from '@prisma/client';
import { renderTemplate } from '../../queue-messaging/queue-templates';
import { OnlineHooks } from '../online-hooks';
import { clockTime, reasonInWords, updateMessage } from './online-messages';
import { OnlineMessenger } from './online-messenger.service';
import { OnlineNotifierService, onlineStatusUrl } from './online-notifier.service';

const TZ = 'Asia/Kolkata';
/** 8:40 pm in Kolkata. */
const READY_BY = new Date('2026-12-05T15:10:00.000Z');

const base = { fulfilment: 'DELIVERY' as const, readyBy: null, riderName: null, cancelledBy: null, cancelReason: null };

describe('updateMessage', () => {
  it('accepted: says when it will be ready, in the outlet time zone', () => {
    expect(updateMessage({ ...base, readyBy: READY_BY }, 'ACCEPTED', TZ)).toBe('We have accepted your order. It will be ready by 8:40 pm.');
    expect(updateMessage(base, 'ACCEPTED', TZ)).toBe('We have accepted your order and are getting it ready.');
  });

  it('ready: pickup vs delivery', () => {
    expect(updateMessage({ ...base, fulfilment: 'PICKUP' }, 'READY', TZ)).toBe('Your order is ready for pickup.');
    expect(updateMessage(base, 'READY', TZ)).toBe('Your order is ready and will be on its way shortly.');
  });

  it('dispatched: names the rider', () => {
    expect(updateMessage({ ...base, riderName: 'Ravi' }, 'DISPATCHED', TZ)).toBe('Your order is out for delivery with Ravi.');
    expect(updateMessage(base, 'DISPATCHED', TZ)).toBe('Your order is out for delivery.');
  });

  it('delivered: delivery vs pickup', () => {
    expect(updateMessage(base, 'DELIVERED', TZ)).toBe('Your order has been delivered. Enjoy your meal!');
    expect(updateMessage({ ...base, fulfilment: 'PICKUP' }, 'DELIVERED', TZ)).toBe('Thank you for picking up your order. Enjoy your meal!');
  });

  it('cancelled: the reason in plain words, or the customer\'s own cancel', () => {
    expect(updateMessage({ ...base, cancelledBy: 'RESTAURANT', cancelReason: 'store_busy' }, 'CANCELLED', TZ)).toBe(
      'Sorry, we could not take your order because we are too busy to take new orders right now.',
    );
    expect(updateMessage({ ...base, cancelledBy: 'RESTAURANT', cancelReason: 'weird_code' }, 'CANCELLED', TZ)).toBe(
      'Sorry, we could not take your order because we could not complete it.',
    );
    expect(updateMessage({ ...base, cancelledBy: 'CUSTOMER' }, 'CANCELLED', TZ)).toBe('Your order has been cancelled, as you asked.');
  });

  it('has words for every reason code', () => {
    for (const code of ['item_out_of_stock', 'store_closed', 'store_busy', 'rider_not_available', 'out_of_delivery_radius', 'connectivity_issue', 'total_mismatch', 'invalid_item', 'option_out_of_stock', 'invalid_option', 'unspecified']) {
      expect(reasonInWords(code)).not.toBe('');
    }
    expect(reasonInWords(null)).toBe('we could not complete it');
  });

  it('formats a clock time on a 12-hour clock', () => {
    expect(clockTime(READY_BY, TZ)).toBe('8:40 pm');
    expect(clockTime(new Date('2026-12-05T06:30:00.000Z'), TZ)).toBe('12:00 pm');
  });
});

describe('templates', () => {
  it('ONLINE_OTP and ONLINE_UPDATE render in plain words', () => {
    expect(renderTemplate('ONLINE_OTP', 'en', { outlet: 'Pegs & Bottles', code: '482913' })).toBe(
      'Your Pegs & Bottles ordering code is 482913. It is valid for 5 minutes. Please do not share it with anyone.',
    );
    expect(renderTemplate('ONLINE_UPDATE', 'en', { number: 'W-0012', outlet: 'Pegs & Bottles', message: 'Your order is ready for pickup.', statusUrl: 'https://x/o/s/abc' })).toBe(
      'Order W-0012 at Pegs & Bottles: Your order is ready for pickup. Track your order: https://x/o/s/abc',
    );
  });
});

function setup() {
  const hooks = new OnlineHooks();
  const repo = { outlet: jest.fn(async () => ({ name: 'Pegs & Bottles', timezone: TZ })), createMessage: jest.fn(async () => ({})) };
  const messenger = new OnlineMessenger(repo as any);
  const svc = new OnlineNotifierService(hooks, repo as any, messenger);
  svc.onModuleInit();
  return { hooks, repo, svc };
}

const order = (over: Partial<OnlineOrder> = {}): OnlineOrder =>
  ({
    id: 'on1', tenantId: 't1', outletId: 'o1', kind: 'OWN', displayNumber: 'W-0012', fulfilment: 'DELIVERY', customerPhone: '+919876543210',
    publicToken: 'tok123', readyBy: READY_BY, riderName: 'Ravi', cancelledBy: null, cancelReason: null, ...over,
  }) as OnlineOrder;

describe('OnlineNotifierService', () => {
  it('binds itself into OnlineHooks on init', () => {
    expect(setup().hooks.isBound.notifier).toBe(true);
  });

  it('queues an ONLINE_UPDATE session text for an own order (accepted with the ready-by time)', async () => {
    const { hooks, repo } = setup();
    await hooks.notify(order(), 'ACCEPTED');
    expect(repo.createMessage).toHaveBeenCalledWith({
      tenantId: 't1',
      kind: 'ONLINE_UPDATE',
      toE164: '+919876543210',
      locale: 'en',
      vars: expect.objectContaining({ number: 'W-0012', message: 'We have accepted your order. It will be ready by 8:40 pm.' }),
      body: expect.stringContaining('Order W-0012 at Pegs & Bottles: We have accepted your order. It will be ready by 8:40 pm.'),
    });
    expect((repo.createMessage.mock.calls[0] as any)[0].body).toContain(onlineStatusUrl('tok123'));
  });

  it('sends one message per event with the right wording', async () => {
    const { hooks, repo } = setup();
    for (const e of ['READY', 'DISPATCHED', 'DELIVERED'] as const) await hooks.notify(order(), e);
    await hooks.notify(order({ cancelledBy: 'RESTAURANT', cancelReason: 'store_closed' }), 'CANCELLED');
    const bodies = repo.createMessage.mock.calls.map((c: any) => c[0].body as string);
    expect(bodies[0]).toContain('Your order is ready and will be on its way shortly.');
    expect(bodies[1]).toContain('out for delivery with Ravi.');
    expect(bodies[2]).toContain('Your order has been delivered.');
    expect(bodies[3]).toContain('because we are closed right now.');
  });

  it('skips aggregator orders and orders without a phone', async () => {
    const { hooks, repo } = setup();
    await hooks.notify(order({ kind: 'SWIGGY' }), 'READY');
    await hooks.notify(order({ customerPhone: null }), 'READY');
    expect(repo.createMessage).not.toHaveBeenCalled();
  });

  it('never throws and keeps the phone out of the log when the outbox write fails', async () => {
    const { svc, repo } = setup();
    repo.createMessage.mockRejectedValueOnce(new Error('db down'));
    const warn = jest.spyOn((svc as any).logger, 'warn').mockImplementation(() => undefined);
    await expect(svc.notify(order(), 'READY')).resolves.toBeUndefined();
    expect(warn).toHaveBeenCalledTimes(1);
    expect(String(warn.mock.calls[0][0])).not.toContain('9876543210');
    expect(String(warn.mock.calls[0][0])).toContain('db down');
  });
});
