import { OnlineNotifyEvent } from '../online-hooks';

/**
 * Plain-words copy of the own-ordering WhatsApp updates (PLAN 2.7). Pure: no I/O. `{message}` of the ONLINE_UPDATE
 * template is the sentence built here; the template adds the order number, the outlet and the tracking link.
 */

/** Reason codes (PLAN 2.3) in words a customer understands, to follow "because". */
const REASON_WORDS: Record<string, string> = {
  item_out_of_stock: 'an item in your order is out of stock',
  store_closed: 'we are closed right now',
  store_busy: 'we are too busy to take new orders right now',
  rider_not_available: 'we have no rider available right now',
  out_of_delivery_radius: 'your address is outside our delivery area',
  connectivity_issue: 'of a technical problem on our side',
  total_mismatch: 'the order total did not add up',
  invalid_item: 'an item in your order is not available',
  option_out_of_stock: 'an option you chose is out of stock',
  invalid_option: 'an option you chose is not available',
  unspecified: 'we could not complete it',
};

/** "an item in your order is out of stock"; an unknown code falls back to the generic wording. */
export function reasonInWords(code: string | null | undefined): string {
  return REASON_WORDS[code ?? ''] ?? REASON_WORDS.unspecified;
}

/** "8:40 pm" in the outlet's time zone (12-hour clock, lower-case am/pm, plain spaces). */
export function clockTime(at: Date, timeZone: string): string {
  return new Intl.DateTimeFormat('en-US', { timeZone, hour: 'numeric', minute: '2-digit', hour12: true })
    .format(at)
    .replace(/\s/g, ' ')
    .toLowerCase();
}

export interface MessageOrder {
  fulfilment: 'DELIVERY' | 'PICKUP';
  readyBy: Date | null;
  riderName: string | null;
  cancelledBy: 'RESTAURANT' | 'CUSTOMER' | 'PLATFORM' | null;
  cancelReason: string | null;
}

/** The sentence for `event`. `timeZone` is the outlet's. */
export function updateMessage(order: MessageOrder, event: OnlineNotifyEvent, timeZone: string): string {
  const pickup = order.fulfilment === 'PICKUP';
  switch (event) {
    case 'ACCEPTED':
      return order.readyBy
        ? `We have accepted your order. It will be ready by ${clockTime(order.readyBy, timeZone)}.`
        : 'We have accepted your order and are getting it ready.';
    case 'READY':
      return pickup ? 'Your order is ready for pickup.' : 'Your order is ready and will be on its way shortly.';
    case 'DISPATCHED': {
      const rider = order.riderName?.trim();
      return rider ? `Your order is out for delivery with ${rider}.` : 'Your order is out for delivery.';
    }
    case 'DELIVERED':
      return pickup ? 'Thank you for picking up your order. Enjoy your meal!' : 'Your order has been delivered. Enjoy your meal!';
    case 'CANCELLED':
      return order.cancelledBy === 'CUSTOMER'
        ? 'Your order has been cancelled, as you asked.'
        : `Sorry, we could not take your order because ${reasonInWords(order.cancelReason)}.`;
  }
}
