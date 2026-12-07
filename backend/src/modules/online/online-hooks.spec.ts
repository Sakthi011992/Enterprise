import { OnlineOrder } from '@prisma/client';
import { OnlineHooks } from './online-hooks';

const order = { id: 'o1' } as OnlineOrder;

describe('OnlineHooks', () => {
  it('every call is a no-op while unbound', async () => {
    const hooks = new OnlineHooks();
    expect(hooks.isBound).toEqual({ placed: false, availability: false, ticketsDone: false, notifier: false });
    await expect(hooks.onPlaced('x')).resolves.toBeUndefined();
    await expect(hooks.onAvailabilityChanged('out', ['p'], false)).resolves.toBeUndefined();
    await expect(hooks.onOrderTicketsDone('ord')).resolves.toBeUndefined();
    await expect(hooks.notify(order, 'ACCEPTED')).resolves.toBeUndefined();
  });

  it('calls the bound handlers with their arguments', async () => {
    const hooks = new OnlineHooks();
    const placed = jest.fn().mockResolvedValue(undefined);
    const availability = jest.fn().mockResolvedValue(undefined);
    const ticketsDone = jest.fn().mockResolvedValue(undefined);
    const notify = jest.fn().mockResolvedValue(undefined);
    hooks.bindOnPlaced(placed);
    hooks.bindOnAvailabilityChanged(availability);
    hooks.bindOnOrderTicketsDone(ticketsDone);
    hooks.bindNotifier({ notify });
    expect(hooks.isBound).toEqual({ placed: true, availability: true, ticketsDone: true, notifier: true });

    await hooks.onPlaced('x');
    await hooks.onAvailabilityChanged('out', ['p1', 'p2'], true);
    await hooks.onOrderTicketsDone('ord');
    await hooks.notify(order, 'DELIVERED');
    expect(placed).toHaveBeenCalledWith('x');
    expect(availability).toHaveBeenCalledWith('out', ['p1', 'p2'], true);
    expect(ticketsDone).toHaveBeenCalledWith('ord');
    expect(notify).toHaveBeenCalledWith(order, 'DELIVERED');
  });

  it('skips the availability handler when no product changed', async () => {
    const hooks = new OnlineHooks();
    const availability = jest.fn().mockResolvedValue(undefined);
    hooks.bindOnAvailabilityChanged(availability);
    await hooks.onAvailabilityChanged('out', [], false);
    expect(availability).not.toHaveBeenCalled();
  });

  it('logs and swallows a failing handler', async () => {
    const hooks = new OnlineHooks();
    hooks.bindOnPlaced(() => Promise.reject(new Error('boom')));
    hooks.bindOnOrderTicketsDone(() => Promise.reject('plain'));
    await expect(hooks.onPlaced('x')).resolves.toBeUndefined();
    await expect(hooks.onOrderTicketsDone('y')).resolves.toBeUndefined();
  });
});
