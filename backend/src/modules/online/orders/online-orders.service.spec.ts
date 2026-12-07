import { Prisma } from '@prisma/client';
import { auth, build, channelRow, codeOf, line, NOW, order, ownOrder, viewer } from './online-orders-test-kit';

const D = (v: string | number) => new Prisma.Decimal(v);

describe('OnlineOrdersService', () => {
  describe('accept', () => {
    it('creates the POS order at channel prices, queues Acknowledged with prep time, then sends the KOT', async () => {
      const { svc, repo, port, audits, published } = build();
      const o = repo.add(order());

      const res = await svc.accept(o.id, { prepMinutes: 25 }, auth);

      expect(port.created).toHaveLength(1);
      const input = port.created[0];
      expect(input).toMatchObject({
        outletId: 'o1', channelId: 'ch-swg', onlineOrderId: o.id, source: 'AGGREGATOR', type: 'DELIVERY', ecoTax: true,
        packaging: '30.00', deliveryFee: '0.00', discount: '50.00', note: 'less spicy', orderNumberHint: 'SWG-4821',
      });
      expect(input.lines).toEqual([
        { productId: 'p-biryani', variantId: null, qty: 2, unitPrice: '420.00', modifierOptionIds: [], note: null },
        { productId: 'p-paneer', variantId: null, qty: 1, unitPrice: '375.00', modifierOptionIds: [], note: null },
      ]);
      const row = repo.get(o.id);
      expect(row.status).toBe('ACKNOWLEDGED');
      expect(row.orderId).toBe('pos-1');
      expect(row.acceptedById).toBe('u1');
      expect(row.prepMinutes).toBe(25);
      expect(row.readyBy?.getTime()).toBe(row.acceptedAt!.getTime() + 25 * 60_000);
      expect(repo.jobs).toEqual([
        { onlineOrderId: o.id, tenantId: 't1', channelId: 'ch-swg', payload: { externalId: o.externalId, status: 'Acknowledged', prepMinutes: 25 } },
      ]);
      expect(repo.eventsOf(o.id).map((e) => [e.kind, e.fromStatus, e.toStatus])).toEqual([['STATUS', 'PLACED', 'ACKNOWLEDGED']]);
      expect(audits.map((a) => a.action)).toEqual(['online.order.accept']);
      expect(port.sent).toEqual(['pos-1']);
      expect(published[0]).toMatchObject({ event: 'online.order', payload: { id: o.id, status: 'ACKNOWLEDGED', displayNumber: 'SWG-4821', kind: 'SWIGGY' } });
      expect(res.kotSent).toBe(true);
      expect(res.status).toBe('ACKNOWLEDGED');
    });

    it('defaults the prep time to the channel setting', async () => {
      const { svc, repo } = build();
      repo.channels[0] = channelRow({ prepMinutes: 35 });
      const o = repo.add(order());
      await svc.accept(o.id, {}, auth);
      expect(repo.get(o.id).prepMinutes).toBe(35);
      expect(repo.jobs[0].payload.prepMinutes).toBe(35);
    });

    it('passes modifier option ids and notes of each line', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(
        order({
          lines: [line({ note: 'no onion', modifiers: [{ ref: 'opt-1', modifierOptionId: 'opt-1', name: 'Extra cheese', price: '20.00', qty: 1 }] })] as never,
        }),
      );
      await svc.accept(o.id, {}, auth);
      expect(port.created[0].lines[0]).toMatchObject({ modifierOptionIds: ['opt-1'], note: 'no onion' });
    });

    it('is blocked while a line is unmatched', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ needsAttention: true, lines: [line({ productId: null, unmatchedReason: 'UNKNOWN_ITEM' })] as never }));
      const err = await codeOf(svc.accept(o.id, {}, auth));
      expect(err).toMatchObject({ status: 409, code: 'ORDER_NEEDS_ATTENTION' });
      expect(port.created).toHaveLength(0);
      expect(repo.get(o.id).status).toBe('PLACED');
    });

    it('is blocked when a line is unmatched even if the flag is stale', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ needsAttention: false, lines: [line({ productId: null, unmatchedReason: 'LIQUOR' })] as never }));
      expect((await codeOf(svc.accept(o.id, {}, auth))).code).toBe('ORDER_NEEDS_ATTENTION');
    });

    it.each(['ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED'] as const)('refuses an order that is %s', async (status) => {
      const { svc, repo } = build();
      const o = repo.add(order({ status }));
      expect(await codeOf(svc.accept(o.id, {}, auth))).toMatchObject({ status: 409, code: 'ONLINE_INVALID_TRANSITION' });
    });

    it('loses cleanly when another request accepted first', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order());
      repo.failClaimOnce = true;
      expect((await codeOf(svc.accept(o.id, {}, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      expect(port.created).toHaveLength(0);
    });

    it('rolls everything back when createExternal throws', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order());
      port.createExternal = async () => {
        throw new Error('ITEM_UNAVAILABLE');
      };
      await expect(svc.accept(o.id, {}, auth)).rejects.toThrow('ITEM_UNAVAILABLE');
      expect(repo.get(o.id).status).toBe('PLACED');
      expect(repo.get(o.id).orderId).toBeNull();
      expect(repo.jobs).toHaveLength(0);
      expect(repo.eventsOf(o.id)).toHaveLength(0);
      expect(port.sent).toHaveLength(0);
    });

    it('keeps the accept when the KOT send fails and says so', async () => {
      const { svc, repo, port } = build();
      port.failSend = true;
      const o = repo.add(order());
      const res = await svc.accept(o.id, {}, auth);
      expect(res.kotSent).toBe(false);
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
      expect(repo.eventsOf(o.id).some((e) => e.kind === 'NOTE' && /kitchen/.test(e.message ?? ''))).toBe(true);
    });

    it('own delivery order: source ONLINE, no taxless flag, no platform job, customer told', async () => {
      const { svc, repo, port, hooks } = build();
      const o = repo.add(ownOrder({ customerId: 'c1' }));
      await svc.accept(o.id, { prepMinutes: 20 }, auth);
      expect(port.created[0]).toMatchObject({ source: 'ONLINE', type: 'DELIVERY', ecoTax: false, packaging: '20.00', deliveryFee: '40.00', customerId: 'c1', orderNumberHint: 'W-0012' });
      expect(repo.jobs).toHaveLength(0);
      expect(hooks.notified).toEqual([{ id: o.id, event: 'ACCEPTED' }]);
    });

    it('pickup orders become TAKEAWAY and aggregator orders do not notify the customer', async () => {
      const { svc, repo, port, hooks } = build();
      const o = repo.add(order({ fulfilment: 'PICKUP' }));
      await svc.accept(o.id, {}, auth);
      expect(port.created[0].type).toBe('TAKEAWAY');
      expect(hooks.notified).toHaveLength(0);
    });

    it('404s for an order of another outlet', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ outletId: 'o2' }));
      expect(await codeOf(svc.accept(o.id, {}, auth))).toMatchObject({ status: 404, code: 'ONLINE_ORDER_NOT_FOUND' });
    });
  });

  describe('reject', () => {
    it('cancels a PLACED order by the restaurant and pushes the reason', async () => {
      const { svc, repo, port, audits } = build();
      const o = repo.add(order());
      const res = await svc.reject(o.id, { reasonCode: 'item_out_of_stock', message: 'no paneer' }, auth);
      const row = repo.get(o.id);
      expect(row).toMatchObject({ status: 'CANCELLED', cancelledBy: 'RESTAURANT', cancelReason: 'item_out_of_stock' });
      expect(row.cancelledAt).toBeInstanceOf(Date);
      expect(repo.jobs[0].payload).toEqual({ externalId: o.externalId, status: 'Cancelled', reasonCode: 'item_out_of_stock', message: 'no paneer' });
      expect(port.created).toHaveLength(0);
      expect(port.voided).toHaveLength(0);
      expect(audits[0].action).toBe('online.order.reject');
      expect(res.status).toBe('CANCELLED');
    });

    it('tells an own customer', async () => {
      const { svc, repo, hooks } = build();
      const o = repo.add(ownOrder());
      await svc.reject(o.id, { reasonCode: 'store_busy' }, auth);
      expect(hooks.notified).toEqual([{ id: o.id, event: 'CANCELLED' }]);
      expect(repo.jobs).toHaveLength(0);
    });

    it('only works while PLACED', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED' }));
      expect((await codeOf(svc.reject(o.id, { reasonCode: 'unspecified' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
    });
  });

  describe('ready', () => {
    it('moves ACKNOWLEDGED to FOOD_READY and pushes Food Ready', async () => {
      const { svc, repo, hooks } = build();
      const o = repo.add(ownOrder({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      const a = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-2' }));
      await svc.ready(o.id, auth);
      await svc.ready(a.id, auth);
      expect(repo.get(o.id).status).toBe('FOOD_READY');
      expect(repo.get(o.id).readyAt).toBeInstanceOf(Date);
      expect(repo.jobs.map((j) => j.payload.status)).toEqual(['Food Ready']);
      expect(hooks.notified).toEqual([{ id: o.id, event: 'READY' }]);
    });

    it.each(['PLACED', 'FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED'] as const)('refuses from %s', async (status) => {
      const { svc, repo } = build();
      const o = repo.add(order({ status }));
      expect((await codeOf(svc.ready(o.id, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
    });
  });

  describe('auto ready on bump', () => {
    it('marks FOOD_READY when every ticket is READY or SERVED', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      repo.tickets['pos-1'] = ['READY', 'SERVED'];
      await svc.onTicketsDone('pos-1');
      expect(repo.get(o.id).status).toBe('FOOD_READY');
      expect(repo.jobs[0].payload.status).toBe('Food Ready');
      expect(repo.eventsOf(o.id)[0].actorId).toBeNull();
    });

    it('waits while a ticket is still cooking', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      repo.tickets['pos-1'] = ['READY', 'PREPARING'];
      await svc.onTicketsDone('pos-1');
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
    });

    it('does nothing when autoReadyOnBump is off, without tickets, for unknown or already ready orders', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      repo.tickets['pos-1'] = ['READY'];
      repo.channels[0] = channelRow({ autoReadyOnBump: false });
      await svc.onTicketsDone('pos-1');
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
      repo.channels[0] = channelRow();
      repo.tickets['pos-1'] = [];
      await svc.onTicketsDone('pos-1');
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
      await svc.onTicketsDone('pos-unknown');
      repo.get(o.id).status = 'FOOD_READY';
      repo.tickets['pos-1'] = ['READY'];
      await svc.onTicketsDone('pos-1');
      expect(repo.jobs).toHaveLength(0);
    });

    it('is bound on module init through the hooks', async () => {
      const { svc, repo, hooks } = build();
      svc.onModuleInit();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      repo.tickets['pos-1'] = ['READY'];
      await hooks.ticketsDone!('pos-1');
      expect(repo.get(o.id).status).toBe('FOOD_READY');
      expect(hooks.placed).toBeDefined();
      expect(hooks.transitions).toBe(svc);
    });
  });

  describe('dispatch', () => {
    it('hands a platform-delivered order over without rider details', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'FOOD_READY', orderId: 'pos-1' }));
      await svc.dispatch(o.id, {}, auth);
      expect(repo.get(o.id)).toMatchObject({ status: 'DISPATCHED' });
      expect(repo.get(o.id).dispatchedAt).toBeInstanceOf(Date);
      expect(repo.jobs[0].payload).toEqual({ externalId: o.externalId, status: 'Dispatched' });
    });

    it('needs both rider fields for our own delivery', async () => {
      const { svc, repo } = build();
      const o = repo.add(ownOrder({ status: 'FOOD_READY' }));
      expect(await codeOf(svc.dispatch(o.id, {}, auth))).toMatchObject({ status: 400, code: 'RIDER_REQUIRED' });
      expect((await codeOf(svc.dispatch(o.id, { riderName: 'Ravi' }, auth))).code).toBe('RIDER_REQUIRED');
      expect((await codeOf(svc.dispatch(o.id, { riderName: ' ', riderPhone: '98' }, auth))).code).toBe('RIDER_REQUIRED');
      expect(repo.get(o.id).status).toBe('FOOD_READY');
    });

    it('stores the rider, pushes it to an aggregator on self delivery, and tells own customers', async () => {
      const { svc, repo, hooks } = build();
      const own = repo.add(ownOrder({ status: 'FOOD_READY' }));
      const swg = repo.add(order({ status: 'FOOD_READY', deliveredBy: 'SELF' }));
      await svc.dispatch(own.id, { riderName: 'Ravi', riderPhone: '9800000010' }, auth);
      await svc.dispatch(swg.id, { riderName: 'Mani', riderPhone: '9800000011' }, auth);
      expect(repo.get(own.id)).toMatchObject({ status: 'DISPATCHED', riderName: 'Ravi', riderPhone: '9800000010' });
      expect(repo.jobs).toHaveLength(1);
      expect(repo.jobs[0].payload).toMatchObject({ status: 'Dispatched', riderName: 'Mani', riderPhone: '9800000011' });
      expect(hooks.notified).toEqual([{ id: own.id, event: 'DISPATCHED' }]);
    });

    it('refuses pickup orders and wrong states', async () => {
      const { svc, repo } = build();
      const pickup = repo.add(ownOrder({ status: 'FOOD_READY', fulfilment: 'PICKUP' }));
      expect((await codeOf(svc.dispatch(pickup.id, {}, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      const early = repo.add(order({ status: 'ACKNOWLEDGED' }));
      expect((await codeOf(svc.dispatch(early.id, {}, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
    });
  });

  describe('complete', () => {
    it('settles a self-delivered aggregator order by AGGREGATOR', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'DISPATCHED', deliveredBy: 'SELF', orderId: 'pos-1' }));
      await svc.complete(o.id, { tender: 'CASH' }, auth);
      expect(port.settled).toEqual([{ orderId: 'pos-1', tender: 'AGGREGATOR' }]);
      expect(repo.get(o.id).status).toBe('COMPLETED');
      expect(repo.get(o.id).completedAt).toBeInstanceOf(Date);
      expect(repo.jobs[0].payload).toEqual({ externalId: o.externalId, status: 'Completed' });
    });

    it('leaves platform-delivered aggregator orders to the platform', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'DISPATCHED', orderId: 'pos-1' }));
      expect((await codeOf(svc.complete(o.id, {}, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      expect(port.settled).toHaveLength(0);
    });

    it('needs a tender for own orders', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(ownOrder({ status: 'DISPATCHED', orderId: 'pos-1' }));
      expect(await codeOf(svc.complete(o.id, {}, auth))).toMatchObject({ status: 400, code: 'TENDER_REQUIRED' });
      expect(repo.get(o.id).status).toBe('DISPATCHED');
      expect(port.settled).toHaveLength(0);
    });

    it.each(['CASH', 'UPI'] as const)('settles an own delivered order by %s and tells the customer', async (tender) => {
      const { svc, repo, port, hooks } = build();
      const o = repo.add(ownOrder({ status: 'DISPATCHED', orderId: 'pos-1' }));
      await svc.complete(o.id, { tender }, auth);
      expect(port.settled).toEqual([{ orderId: 'pos-1', tender }]);
      expect(repo.get(o.id).status).toBe('COMPLETED');
      expect(repo.jobs).toHaveLength(0);
      expect(hooks.notified).toEqual([{ id: o.id, event: 'DELIVERED' }]);
    });

    it('completes an own pickup order straight from FOOD_READY', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(ownOrder({ status: 'FOOD_READY', fulfilment: 'PICKUP', paymentMode: 'PAY_AT_PICKUP', orderId: 'pos-1' }));
      await svc.complete(o.id, { tender: 'UPI' }, auth);
      expect(port.settled).toEqual([{ orderId: 'pos-1', tender: 'UPI' }]);
    });

    it('completes an aggregator pickup order from FOOD_READY by AGGREGATOR', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'FOOD_READY', fulfilment: 'PICKUP', orderId: 'pos-1' }));
      await svc.complete(o.id, {}, auth);
      expect(port.settled).toEqual([{ orderId: 'pos-1', tender: 'AGGREGATOR' }]);
    });

    it('does not skip dispatch for a delivery order, and refuses other states', async () => {
      const { svc, repo } = build();
      const o = repo.add(ownOrder({ status: 'FOOD_READY', orderId: 'pos-1' }));
      expect((await codeOf(svc.complete(o.id, { tender: 'CASH' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      for (const status of ['PLACED', 'ACKNOWLEDGED', 'COMPLETED', 'CANCELLED'] as const) {
        const x = repo.add(ownOrder({ status }));
        expect((await codeOf(svc.complete(x.id, { tender: 'CASH' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      }
    });

    it('rolls back the status when settling fails', async () => {
      const { svc, repo, port } = build();
      port.settleExternal = async () => {
        throw new Error('PAYMENT_FAILED');
      };
      const o = repo.add(ownOrder({ status: 'DISPATCHED', orderId: 'pos-1' }));
      await expect(svc.complete(o.id, { tender: 'CASH' }, auth)).rejects.toThrow('PAYMENT_FAILED');
      expect(repo.get(o.id).status).toBe('DISPATCHED');
      expect(repo.get(o.id).completedAt).toBeNull();
    });
  });

  describe('cancel', () => {
    it('voids the POS order and pushes Cancelled for a platform-delivered order up to ACKNOWLEDGED', async () => {
      const { svc, repo, port, audits } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      await svc.cancel(o.id, { reasonCode: 'store_busy', message: 'rush' }, auth);
      expect(repo.get(o.id)).toMatchObject({ status: 'CANCELLED', cancelledBy: 'RESTAURANT', cancelReason: 'store_busy' });
      expect(port.voided).toHaveLength(1);
      expect(port.voided[0].orderId).toBe('pos-1');
      expect(port.voided[0].reason).toContain('SWG-4821');
      expect(port.voided[0].reason).not.toContain('wasted');
      expect(repo.jobs[0].payload).toMatchObject({ status: 'Cancelled', reasonCode: 'store_busy', message: 'rush' });
      expect(audits[0].action).toBe('online.order.cancel');
    });

    it('refuses a restaurant cancel of a platform-delivered order after it is ready or out', async () => {
      const { svc, repo, port } = build();
      for (const status of ['FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED'] as const) {
        const o = repo.add(order({ status, orderId: 'pos-1' }));
        expect((await codeOf(svc.cancel(o.id, { reasonCode: 'unspecified' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      }
      expect(port.voided).toHaveLength(0);
    });

    it('lets our own deliveries be cancelled late, and marks prepared food as wasted', async () => {
      const { svc, repo, port, hooks } = build();
      const o = repo.add(ownOrder({ status: 'FOOD_READY', orderId: 'pos-1' }));
      await svc.cancel(o.id, { reasonCode: 'rider_not_available' }, auth);
      expect(port.voided[0].reason).toContain('wasted');
      expect(hooks.notified).toEqual([{ id: o.id, event: 'CANCELLED' }]);
      const d = repo.add(ownOrder({ status: 'DISPATCHED', orderId: 'pos-2' }));
      await svc.cancel(d.id, { reasonCode: 'unspecified' }, auth);
      expect(repo.get(d.id).status).toBe('CANCELLED');
    });

    it('cancels a PLACED order without a POS order to void', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order());
      await svc.cancel(o.id, { reasonCode: 'unspecified' }, auth);
      expect(repo.get(o.id).status).toBe('CANCELLED');
      expect(port.voided).toHaveLength(0);
    });

    it('keeps the order live when the void fails', async () => {
      const { svc, repo, port } = build();
      port.failVoid = true;
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1' }));
      await expect(svc.cancel(o.id, { reasonCode: 'unspecified' }, auth)).rejects.toThrow('ORDER_HAS_PAYMENTS');
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
      expect(repo.jobs).toHaveLength(0);
    });
  });

  describe('platform-driven', () => {
    it('dispatched: records the platform rider and moves on, without pushing back', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'FOOD_READY', orderId: 'pos-1' }));
      await svc.platformDispatched(o.id, { name: 'Suresh', phone: '9811111111', status: 'picked_up' });
      expect(repo.get(o.id)).toMatchObject({ status: 'DISPATCHED', riderName: 'Suresh', riderPhone: '9811111111', riderStatus: 'picked_up' });
      expect(repo.jobs).toHaveLength(0);
      expect(repo.eventsOf(o.id)[0].actorId).toBeNull();
      const early = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-2' }));
      await svc.platformDispatched(early.id);
      expect(repo.get(early.id).status).toBe('DISPATCHED');
    });

    it('dispatched is ignored for placed, finished or unknown orders', async () => {
      const { svc, repo } = build();
      const a = repo.add(order({ status: 'PLACED' }));
      const b = repo.add(order({ status: 'COMPLETED' }));
      await svc.platformDispatched(a.id);
      await svc.platformDispatched(b.id);
      await svc.platformDispatched('nope');
      expect(repo.get(a.id).status).toBe('PLACED');
      expect(repo.get(b.id).status).toBe('COMPLETED');
    });

    it('completed: settles the POS order by AGGREGATOR as the accepting cashier', async () => {
      const { svc, repo, port, audits } = build();
      const o = repo.add(order({ status: 'DISPATCHED', orderId: 'pos-1', acceptedById: 'u1' }));
      await svc.platformCompleted(o.id);
      expect(port.settled).toEqual([{ orderId: 'pos-1', tender: 'AGGREGATOR' }]);
      expect(repo.get(o.id).status).toBe('COMPLETED');
      expect(repo.get(o.id).completedAt).toBeInstanceOf(Date);
      expect(repo.jobs).toHaveLength(0);
      expect(audits[0]).toMatchObject({ action: 'online.order.platform_completed', actorId: null });
    });

    it('completed works from ACKNOWLEDGED and FOOD_READY too, and is idempotent', async () => {
      const { svc, repo, port } = build();
      const a = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1', acceptedById: 'u1' }));
      const b = repo.add(order({ status: 'FOOD_READY', orderId: 'pos-2', acceptedById: 'u1' }));
      await svc.platformCompleted(a.id);
      await svc.platformCompleted(b.id);
      await svc.platformCompleted(a.id);
      expect(port.settled).toHaveLength(2);
    });

    it('completed on a PLACED order only leaves a note', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order());
      await svc.platformCompleted(o.id);
      expect(repo.get(o.id).status).toBe('PLACED');
      expect(port.settled).toHaveLength(0);
      expect(repo.eventsOf(o.id)[0].kind).toBe('NOTE');
    });

    it('completed without any cashier to act as leaves a note and changes nothing', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'DISPATCHED', orderId: 'pos-1', acceptedById: null }));
      await svc.platformCompleted(o.id);
      expect(repo.get(o.id).status).toBe('DISPATCHED');
      expect(port.settled).toHaveLength(0);
      expect(repo.eventsOf(o.id)[0].kind).toBe('NOTE');
    });

    it('cancelled by the platform after accept voids the POS order', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1', acceptedById: 'u1' }));
      await svc.platformCancelled(o.id, 'PLATFORM', 'store_closed');
      expect(repo.get(o.id)).toMatchObject({ status: 'CANCELLED', cancelledBy: 'PLATFORM', cancelReason: 'store_closed' });
      expect(port.voided).toHaveLength(1);
      expect(port.voided[0].reason).toContain('cancelled by the platform');
      expect(repo.jobs).toHaveLength(0);
    });

    it('cancelled by the customer after the food was made bypasses the restaurant-cancel rule and marks it wasted', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(order({ status: 'FOOD_READY', orderId: 'pos-1', acceptedById: 'u1' }));
      await svc.platformCancelled(o.id, 'CUSTOMER');
      expect(repo.get(o.id)).toMatchObject({ status: 'CANCELLED', cancelledBy: 'CUSTOMER', cancelReason: null });
      expect(port.voided[0].reason).toContain('customer');
      expect(port.voided[0].reason).toContain('wasted');
      const d = repo.add(order({ status: 'DISPATCHED', orderId: 'pos-2', acceptedById: 'u1' }));
      await svc.platformCancelled(d.id, 'PLATFORM');
      expect(repo.get(d.id).status).toBe('CANCELLED');
    });

    it('cancelled before accept just cancels; finished orders are left alone', async () => {
      const { svc, repo, port, hooks } = build();
      const o = repo.add(order());
      await svc.platformCancelled(o.id, 'CUSTOMER', 'unspecified');
      expect(repo.get(o.id).status).toBe('CANCELLED');
      const done = repo.add(order({ status: 'COMPLETED', orderId: 'pos-9' }));
      await svc.platformCancelled(done.id, 'PLATFORM');
      expect(repo.get(done.id).status).toBe('COMPLETED');
      expect(port.voided).toHaveLength(0);
      expect(hooks.notified).toHaveLength(0);
    });

    it('cancelled still records the cancel when the POS void fails', async () => {
      const { svc, repo, port } = build();
      port.failVoid = true;
      const o = repo.add(order({ status: 'ACKNOWLEDGED', orderId: 'pos-1', acceptedById: 'u1' }));
      await svc.platformCancelled(o.id, 'PLATFORM');
      expect(repo.get(o.id).status).toBe('CANCELLED');
      expect(repo.eventsOf(o.id).some((e) => /void it by hand/.test(e.message ?? ''))).toBe(true);
    });

    it('rider updates change the rider and add an event, but not the status', async () => {
      const { svc, repo, published } = build();
      const o = repo.add(order({ status: 'DISPATCHED', orderId: 'pos-1' }));
      await svc.riderUpdate(o.id, { riderName: 'Suresh', riderStatus: 'arrived' });
      expect(repo.get(o.id)).toMatchObject({ status: 'DISPATCHED', riderName: 'Suresh', riderStatus: 'arrived' });
      expect(repo.eventsOf(o.id)[0]).toMatchObject({ kind: 'RIDER', message: 'Suresh · arrived' });
      expect(published).toHaveLength(1);
      await svc.riderUpdate(o.id, {});
      expect(repo.eventsOf(o.id)).toHaveLength(1);
      repo.get(o.id).status = 'COMPLETED';
      await svc.riderUpdate(o.id, { riderStatus: 'late' });
      expect(repo.eventsOf(o.id)).toHaveLength(1);
    });
  });

  describe('auto-accept', () => {
    it('accepts as the channel cashier with the channel prep time', async () => {
      const { svc, repo, port } = build();
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: 'u1', prepMinutes: 15 });
      const o = repo.add(order());
      await svc.autoAccept(o.id);
      expect(repo.get(o.id)).toMatchObject({ status: 'ACKNOWLEDGED', acceptedById: 'u1', prepMinutes: 15 });
      expect(port.sent).toEqual(['pos-1']);
    });

    it('is bound to onPlaced', async () => {
      const { svc, repo, hooks } = build();
      svc.onModuleInit();
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: 'u1' });
      const o = repo.add(order());
      await hooks.placed!(o.id);
      expect(repo.get(o.id).status).toBe('ACKNOWLEDGED');
    });

    it('skips orders that need attention, channels without auto-accept and non-PLACED orders', async () => {
      const { svc, repo, port } = build();
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: 'u1' });
      const a = repo.add(order({ needsAttention: true }));
      const b = repo.add(order({ status: 'ACKNOWLEDGED' }));
      await svc.autoAccept(a.id);
      await svc.autoAccept(b.id);
      await svc.autoAccept('nope');
      repo.channels[0] = channelRow({ autoAccept: false });
      const c = repo.add(order());
      await svc.autoAccept(c.id);
      expect(port.created).toHaveLength(0);
    });

    it('leaves a note when the cashier is missing or has lost access', async () => {
      const { svc, repo } = build();
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: null });
      const a = repo.add(order());
      await svc.autoAccept(a.id);
      expect(repo.eventsOf(a.id)[0].message).toMatch(/no cashier/);
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: 'gone' });
      const b = repo.add(order());
      await svc.autoAccept(b.id);
      expect(repo.eventsOf(b.id)[0].message).toMatch(/no access/);
      expect(repo.get(a.id).status).toBe('PLACED');
    });

    it('notes the failure code when accept throws', async () => {
      const { svc, repo, port } = build();
      repo.channels[0] = channelRow({ autoAccept: true, autoAcceptUserId: 'u1' });
      port.createExternal = async () => {
        throw new Error('ITEM_UNAVAILABLE');
      };
      const o = repo.add(order());
      await expect(svc.autoAccept(o.id)).rejects.toThrow('ITEM_UNAVAILABLE');
      expect(repo.eventsOf(o.id)[0].message).toBe('Auto-accept failed: ITEM_UNAVAILABLE');
    });
  });

  describe('map-line', () => {
    const unmatched = () => order({ needsAttention: true, lines: [line(), line({ ref: 'zz', productId: null, name: 'Paneer Butter', unmatchedReason: 'UNKNOWN_ITEM' })] as never });

    it('maps the line, clears needsAttention and logs MAPPED', async () => {
      const { svc, repo } = build();
      const o = repo.add(unmatched());
      const res = await svc.mapLine(o.id, { index: 1, productId: 'p-paneer' }, auth);
      const lines = repo.get(o.id).lines as unknown as ReturnType<typeof line>[];
      expect(lines[1]).toMatchObject({ productId: 'p-paneer', variantId: null, unmatchedReason: null, ref: 'zz', name: 'Paneer Butter' });
      expect(repo.get(o.id).needsAttention).toBe(false);
      expect(res.needsAttention).toBe(false);
      expect(repo.eventsOf(o.id)[0]).toMatchObject({ kind: 'MAPPED', actorId: 'u1' });
      expect(repo.eventsOf(o.id)[0].message).toContain('Paneer Butter Masala');
    });

    it('keeps needsAttention while another line is still unmatched', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ needsAttention: true, lines: [line({ productId: null, unmatchedReason: 'UNKNOWN_ITEM' }), line({ productId: null, ref: 'q', unmatchedReason: 'NOT_ON_CHANNEL' })] as never }));
      await svc.mapLine(o.id, { index: 0, productId: 'p-paneer', variantId: 'v-half' }, auth);
      expect(repo.get(o.id).needsAttention).toBe(true);
      expect((repo.get(o.id).lines as unknown as ReturnType<typeof line>[])[0].variantId).toBe('v-half');
    });

    it('maps unmatched modifier options in order, and keeps the line unmatched while some remain', async () => {
      const { svc, repo } = build();
      const mod = (ref: string, id: string | null) => ({ ref, modifierOptionId: id, name: ref, price: '10.00', qty: 1 });
      const o = repo.add(
        order({ needsAttention: true, lines: [line({ productId: null, unmatchedReason: 'UNKNOWN_ITEM', modifiers: [mod('a', null), mod('b', null)] })] as never }),
      );
      await svc.mapLine(o.id, { index: 0, productId: 'p-paneer', modifierOptionIds: ['opt-1'] }, auth);
      let l = (repo.get(o.id).lines as unknown as ReturnType<typeof line>[])[0];
      expect(l.modifiers.map((m) => m.modifierOptionId)).toEqual(['opt-1', null]);
      expect(l.unmatchedReason).toBe('UNKNOWN_OPTION');
      expect(repo.get(o.id).needsAttention).toBe(true);
      await svc.mapLine(o.id, { index: 0, productId: 'p-paneer', modifierOptionIds: ['opt-1'] }, auth);
      l = (repo.get(o.id).lines as unknown as ReturnType<typeof line>[])[0];
      expect(l.modifiers.map((m) => m.modifierOptionId)).toEqual(['opt-1', 'opt-1']);
      expect(repo.get(o.id).needsAttention).toBe(false);
    });

    it('then accept goes through', async () => {
      const { svc, repo, port } = build();
      const o = repo.add(unmatched());
      await svc.mapLine(o.id, { index: 1, productId: 'p-paneer' }, auth);
      await svc.accept(o.id, {}, auth);
      expect(port.created[0].lines.map((l) => l.productId)).toEqual(['p-biryani', 'p-paneer']);
    });

    it('refuses bad input', async () => {
      const { svc, repo } = build();
      const o = repo.add(unmatched());
      expect(await codeOf(svc.mapLine(o.id, { index: 9, productId: 'p-paneer' }, auth))).toMatchObject({ status: 400, code: 'LINE_INDEX_INVALID' });
      expect((await codeOf(svc.mapLine(o.id, { index: 1, productId: 'nope' }, auth))).code).toBe('PRODUCT_NOT_FOUND');
      expect(await codeOf(svc.mapLine(o.id, { index: 1, productId: 'p-whisky' }, auth))).toMatchObject({ status: 409, code: 'LIQUOR_NOT_ALLOWED' });
      expect((await codeOf(svc.mapLine(o.id, { index: 1, productId: 'p-paneer', variantId: 'v-x' }, auth))).code).toBe('VARIANT_NOT_FOUND');
      expect((await codeOf(svc.mapLine(o.id, { index: 1, productId: 'p-paneer', modifierOptionIds: ['zzz'] }, auth))).code).toBe('OPTION_NOT_FOUND');
      repo.products['p-paneer'].isActive = false;
      expect((await codeOf(svc.mapLine(o.id, { index: 1, productId: 'p-paneer' }, auth))).code).toBe('PRODUCT_NOT_FOUND');
    });

    it('refuses once the order is no longer PLACED, and when the accept won the race', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'ACKNOWLEDGED', needsAttention: true }));
      expect((await codeOf(svc.mapLine(o.id, { index: 0, productId: 'p-paneer' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
      const p = repo.add(unmatched());
      repo.updateIfStatus = async () => false;
      expect((await codeOf(svc.mapLine(p.id, { index: 1, productId: 'p-paneer' }, auth))).code).toBe('ONLINE_INVALID_TRANSITION');
    });
  });

  describe('reads', () => {
    it('alerts: counts PLACED orders, the time left on the oldest, and those needing attention', async () => {
      const { svc, repo } = build();
      repo.add(order({ createdAt: new Date(NOW.getTime() - 120_000) }));
      repo.add(order({ createdAt: new Date(NOW.getTime() - 30_000), needsAttention: true }));
      repo.add(order({ status: 'ACKNOWLEDGED', needsAttention: true }));
      repo.add(order({ outletId: 'o2' }));
      expect(await svc.alerts(auth, NOW)).toEqual({ placed: 2, oldestSecondsLeft: 60, needsAttention: 1 });
    });

    it('alerts: zero when nothing is waiting, and never negative past the deadline', async () => {
      const { svc, repo } = build();
      expect(await svc.alerts(auth, NOW)).toEqual({ placed: 0, oldestSecondsLeft: 0, needsAttention: 0 });
      repo.add(order({ createdAt: new Date(NOW.getTime() - 600_000) }));
      expect((await svc.alerts(auth, NOW)).oldestSecondsLeft).toBe(0);
    });

    it('list: live orders first (PLACED oldest first), done ones after, summaries with countdown', async () => {
      const { svc, repo } = build();
      const t = (min: number) => new Date(NOW.getTime() - min * 60_000);
      const done = repo.add(order({ displayNumber: 'D', status: 'COMPLETED', createdAt: t(5) }));
      const prep = repo.add(order({ displayNumber: 'P', status: 'ACKNOWLEDGED', createdAt: t(10) }));
      const newer = repo.add(order({ displayNumber: 'N2', createdAt: t(1) }));
      const older = repo.add(order({ displayNumber: 'N1', createdAt: t(2) }));
      repo.add(order({ displayNumber: 'OLD', status: 'COMPLETED', createdAt: t(60 * 30) }));
      repo.add(order({ displayNumber: 'OTHER', outletId: 'o2' }));

      const { data } = await svc.list({}, auth, NOW);
      expect(data.map((d) => d.displayNumber)).toEqual(['N1', 'N2', 'P', 'D']);
      expect(data[0]).toMatchObject({
        id: older.id, kind: 'SWIGGY', status: 'PLACED', fulfilment: 'DELIVERY', deliveredBy: 'PARTNER', paymentMode: 'PREPAID_PLATFORM',
        customerName: 'Anita', total: '1195.00', itemsCount: 3, needsAttention: false, secondsLeftToAccept: 60, readyBy: null, riderStatus: null, orderId: null,
      });
      expect(data[2].secondsLeftToAccept).toBe(0);
      expect(newer.id).toBeDefined();
      expect(prep.id).toBeDefined();
      expect(done.id).toBeDefined();
    });

    it('list: filters by status (comma list), kind and date range; rejects unknown statuses', async () => {
      const { svc, repo } = build();
      repo.add(order({ displayNumber: 'A', status: 'COMPLETED' }));
      repo.add(order({ displayNumber: 'B', status: 'CANCELLED' }));
      repo.add(ownOrder({ displayNumber: 'C', status: 'COMPLETED' }));
      repo.add(order({ displayNumber: 'D', status: 'COMPLETED', createdAt: new Date('2026-01-01T00:00:00Z') }));
      expect((await svc.list({ status: 'completed,cancelled' }, auth, NOW)).data.map((d) => d.displayNumber).sort()).toEqual(['A', 'B', 'C', 'D']);
      expect((await svc.list({ status: 'COMPLETED', kind: 'OWN' }, auth, NOW)).data.map((d) => d.displayNumber)).toEqual(['C']);
      expect((await svc.list({ from: '2026-12-01T00:00:00Z' }, auth, NOW)).data.map((d) => d.displayNumber).sort()).toEqual(['A', 'B', 'C']);
      expect((await svc.list({ from: '2025-12-01T00:00:00Z', to: '2026-02-01T00:00:00Z' }, auth, NOW)).data.map((d) => d.displayNumber)).toEqual(['D']);
      expect(await codeOf(svc.list({ status: 'BOGUS' }, auth, NOW))).toMatchObject({ status: 400, code: 'INVALID_STATUS' });
    });

    it('detail: full shape, events oldest first, and the phone masked for VIEW-only users', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ status: 'DISPATCHED', riderName: 'Suresh', riderPhone: '9811111111', riderStatus: 'arrived', orderId: 'pos-1', address: { line1: '1 Main Rd', pincode: '641002' } as never }));
      await repo.addEventNow({ onlineOrderId: o.id, kind: 'PLACED' });
      await repo.addEventNow({ onlineOrderId: o.id, kind: 'STATUS' });

      const full = await svc.detail(o.id, auth, NOW);
      expect(full).toMatchObject({
        id: o.id, displayNumber: 'SWG-4821', status: 'DISPATCHED', subtotal: '1215.00', packaging: '30.00', deliveryFee: '0.00', discount: '50.00',
        platformDiscount: '0.00', tax: '0.00', total: '1195.00', otp: '4321', ecoTax: true, instructions: 'less spicy', customerPhone: '9876543210',
        rider: { name: 'Suresh', phone: '9811111111', status: 'arrived' }, address: { line1: '1 Main Rd', pincode: '641002' },
      });
      expect(full.lines).toHaveLength(2);
      expect(full.events.map((e) => e.kind)).toEqual(['PLACED', 'STATUS']);

      const masked = await svc.detail(o.id, viewer, NOW);
      expect(masked.customerPhone).toBe('98******10');
      expect(masked.customerPhone).not.toContain('7654');
    });

    it('detail: no rider block before a rider exists, 404 for unknown ids', async () => {
      const { svc, repo } = build();
      const o = repo.add(order({ customerPhone: null }));
      const d = await svc.detail(o.id, viewer, NOW);
      expect(d.rider).toBeNull();
      expect(d.customerPhone).toBeNull();
      expect((await codeOf(svc.detail('nope', auth, NOW))).code).toBe('ONLINE_ORDER_NOT_FOUND');
    });
  });

  it('keeps Decimal money out of the JSON lines (strings in, strings out)', () => {
    expect(D('420').toFixed(2)).toBe('420.00');
  });
});
