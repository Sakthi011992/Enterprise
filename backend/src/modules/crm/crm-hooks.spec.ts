import { CrmHooks } from './crm-hooks';
import { codeOf } from './crm-test-kit';

const handlers = () => ({
  onOrderPaid: jest.fn(async () => undefined),
  onRefund: jest.fn(async () => undefined),
  redeem: jest.fn(async () => undefined),
  findOrCreateByPhone: jest.fn(async () => ({ id: 'c1', created: true })),
  attachGuestOrder: jest.fn(async () => undefined),
});
const tx = {} as any;

describe('CrmHooks', () => {
  it('is a no-op until bound, except redeem which refuses', async () => {
    const h = new CrmHooks();
    expect(h.isBound).toBe(false);
    await expect(h.onOrderPaid(tx, 'o1')).resolves.toBeUndefined();
    await expect(h.onRefund(tx, 'o1', 1)).resolves.toBeUndefined();
    expect(await h.findOrCreateByPhone(tx, { tenantId: 't', name: 'A', phoneE164: '+919876543210', source: 'QUEUE' })).toBeNull();
    expect(() => h.attachGuestOrder('o1', '9876543210')).not.toThrow();
    expect((await codeOf(h.redeem(tx, { orderId: 'o', paymentId: 'p', points: 20, amount: 5, amountDue: 100, createdById: null }))).code).toBe('LOYALTY_NO_CUSTOMER');
  });

  it('forwards every call to the bound handlers', async () => {
    const h = new CrmHooks();
    const m = handlers();
    h.bind(m);
    await h.onOrderPaid(tx, 'o1');
    await h.onRefund(tx, 'o1', 0.5, 0.25);
    await h.redeem(tx, { orderId: 'o1', paymentId: 'p1', points: 20, amount: 5, amountDue: 100, createdById: 'u' });
    const ref = await h.findOrCreateByPhone(tx, { tenantId: 't', name: 'A', phoneE164: '+919876543210', source: 'RESERVATION' });
    expect(m.onOrderPaid).toHaveBeenCalledWith(tx, 'o1');
    expect(m.onRefund).toHaveBeenCalledWith(tx, 'o1', 0.5, 0.25);
    expect(m.redeem).toHaveBeenCalledTimes(1);
    expect(ref).toEqual({ id: 'c1', created: true });
  });

  it('defaults the previous refund ratio to 0', async () => {
    const h = new CrmHooks();
    const m = handlers();
    h.bind(m);
    await h.onRefund(tx, 'o1', 1);
    expect(m.onRefund).toHaveBeenCalledWith(tx, 'o1', 1, 0);
  });

  it('guest attach is fire-and-forget: it needs both ids and swallows failures', async () => {
    const h = new CrmHooks();
    const m = handlers();
    m.attachGuestOrder.mockRejectedValueOnce(new Error('boom'));
    h.bind(m);
    h.attachGuestOrder(null, '9876543210');
    h.attachGuestOrder('o1', null);
    expect(m.attachGuestOrder).not.toHaveBeenCalled();
    h.attachGuestOrder('o1', '9876543210');
    await new Promise((r) => setImmediate(r));
    expect(m.attachGuestOrder).toHaveBeenCalledWith('o1', '9876543210');
  });
});
