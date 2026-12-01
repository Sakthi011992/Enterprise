import { CrmService } from './crm.service';
import { CrmHooks } from './crm-hooks';
import { auth, cfg, codeOf, customer, D, FakeCrmRepo, item } from './crm-test-kit';

function setup(config = cfg()) {
  const repo = new FakeCrmRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const svc = new CrmService(repo as any, configSvc, {} as any, new CrmHooks());
  return { svc, repo, config };
}

const tx = {} as any;

/** A paid order with food and liquor lines; `points` paid by a LOYALTY payment line. */
function paidOrder(repo: FakeCrmRepo, customerId: string | null, lines: [number, boolean][], points = 0, pointValue = 0.25) {
  const total = lines.reduce((s, [a]) => s + a, 0);
  const o = repo.addOrder({ customerId, grandTotal: D(total), status: 'PAID' });
  repo.items.set(o.id, lines.map(([a, liquor]) => item(a, liquor)));
  if (points) repo.payments.push({ orderId: o.id, amount: D(points * pointValue), status: 'PAID', paymentMethod: 'LOYALTY' });
  return o;
}

describe('onOrderPaid: visit, spend, tier and earn', () => {
  it('exit test 2: 2400 food + 1600 liquor earns 48 points (food only, Member 1x), visit 1, spend 4000', async () => {
    const { svc, repo } = setup();
    const c = customer({ name: 'Anita P' });
    repo.customers.push(c);
    const o = paidOrder(repo, c.id, [[2400, false], [1600, true]]);
    await svc.onOrderPaid(tx, o.id);
    expect(c).toMatchObject({ pointsBalance: 48, visits: 1, tierKey: 'MEMBER' });
    expect(c.lifetimeSpend.toFixed(2)).toBe('4000.00');
    expect(c.lastVisitAt).toBeInstanceOf(Date);
    expect(repo.ledgerRows.map((l) => [l.type, l.points, l.orderId])).toEqual([['EARN', 48, o.id]]);
  });

  it('counts liquor when earnOnLiquor is on', async () => {
    const config = cfg();
    config.loyalty.earnOnLiquor = true;
    const { svc, repo } = setup(config);
    const c = customer();
    repo.customers.push(c);
    await svc.onOrderPaid(tx, paidOrder(repo, c.id, [[2400, false], [1600, true]]).id);
    expect(c.pointsBalance).toBe(80);
  });

  it('applies the multiplier of the tier held before the order, then upgrades the tier by new spend', async () => {
    const { svc, repo } = setup();
    const c = customer({ tierKey: 'MEMBER', lifetimeSpend: D(49000) });
    repo.customers.push(c);
    await svc.onOrderPaid(tx, paidOrder(repo, c.id, [[2000, false]]).id);
    expect(c.pointsBalance).toBe(40); // 2000 x 2/100 x 1.0 (still Member when the bill was paid)
    expect(c.tierKey).toBe('SILVER'); // 51,000 lifetime spend
    await svc.onOrderPaid(tx, paidOrder(repo, c.id, [[1000, false]]).id);
    expect(c.pointsBalance).toBe(40 + 25); // 1000 x 2/100 x 1.25
  });

  it('never downgrades a tier on payment', async () => {
    const { svc, repo } = setup();
    const c = customer({ tierKey: 'GOLD', lifetimeSpend: D(10) }); // refunds brought spend down
    repo.customers.push(c);
    await svc.onOrderPaid(tx, paidOrder(repo, c.id, [[100, false]]).id);
    expect(c.tierKey).toBe('GOLD');
  });

  it('exit test 3: 40 points redeemed on a 1000 bill earns 19 on the 990 paid in cash; spend excludes the points part', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 8 }); // 48 - 40 already debited by the redeem
    repo.customers.push(c);
    const o = paidOrder(repo, c.id, [[1000, false]], 40);
    await svc.onOrderPaid(tx, o.id);
    expect(c.pointsBalance).toBe(8 + 19);
    expect(c.lifetimeSpend.toFixed(2)).toBe('990.00');
  });

  it('earns nothing when loyalty is off, but still records the visit and spend', async () => {
    const config = cfg();
    config.loyalty.enabled = false;
    const { svc, repo } = setup(config);
    const c = customer();
    repo.customers.push(c);
    await svc.onOrderPaid(tx, paidOrder(repo, c.id, [[1000, false]]).id);
    expect(c).toMatchObject({ pointsBalance: 0, visits: 1 });
    expect(repo.ledgerRows).toHaveLength(0);
  });

  it('ignores voided lines (the repository filters them) and orders without a customer or with an erased one', async () => {
    const { svc, repo } = setup();
    const c = customer();
    const gone = customer({ erasedAt: new Date() });
    repo.customers.push(c, gone);
    const o = repo.addOrder({ customerId: c.id, grandTotal: D(500) });
    repo.items.set(o.id, [item(500, false), item(900, false, 'VOIDED')]);
    await svc.onOrderPaid(tx, o.id);
    expect(c.pointsBalance).toBe(10);
    await svc.onOrderPaid(tx, paidOrder(repo, null, [[100, false]]).id);
    await svc.onOrderPaid(tx, paidOrder(repo, gone.id, [[100, false]]).id);
    expect(gone.visits).toBe(0);
    expect(repo.ledgerRows).toHaveLength(1);
  });
});

describe('redeem: limits and the concurrency guard', () => {
  const input = (over: any = {}) => ({ orderId: 'ord1', paymentId: 'pay1', points: 40, amount: 10, amountDue: 1000, createdById: 'u1', ...over });

  function withOrder(balance = 48) {
    const s = setup();
    const c = customer({ pointsBalance: balance });
    s.repo.customers.push(c);
    s.repo.addOrder({ id: 'ord1', customerId: c.id, grandTotal: D(1000) });
    return { ...s, c };
  }

  it('debits the balance and writes a REDEEM line tied to the payment', async () => {
    const { svc, repo, c } = withOrder();
    await svc.redeem(tx, input());
    expect(c.pointsBalance).toBe(8);
    expect(repo.ledgerRows).toEqual([expect.objectContaining({ type: 'REDEEM', points: -40, orderId: 'ord1', paymentId: 'pay1' })]);
  });

  it('needs a customer on the order', async () => {
    const { svc, repo } = withOrder();
    repo.orders.get('ord1')!.customerId = null;
    expect(await codeOf(svc.redeem(tx, input()))).toMatchObject({ status: 400, code: 'LOYALTY_NO_CUSTOMER' });
  });

  it('refuses when the balance does not cover it (INSUFFICIENT)', async () => {
    const { svc, repo, c } = withOrder(30);
    expect(await codeOf(svc.redeem(tx, input()))).toMatchObject({ status: 409, code: 'LOYALTY_INSUFFICIENT' });
    expect(c.pointsBalance).toBe(30);
    expect(repo.ledgerRows).toHaveLength(0);
  });

  it('refuses above the share of the bill, below the minimum, and when the amount does not match the points', async () => {
    const { svc } = withOrder(5000);
    // 50% of 100 = 50 -> 200 points max; 201 is over
    expect(await codeOf(svc.redeem(tx, input({ points: 204, amount: 51, amountDue: 100 })))).toMatchObject({ status: 400, code: 'LOYALTY_OVER_LIMIT', details: { max: 200, min: 20 } });
    expect((await codeOf(svc.redeem(tx, input({ points: 10, amount: 2.5 })))).code).toBe('LOYALTY_OVER_LIMIT');
    expect((await codeOf(svc.redeem(tx, input({ points: 40, amount: 12 })))).code).toBe('LOYALTY_POINTS_MISMATCH');
    expect((await codeOf(svc.redeem(tx, input({ points: 0, amount: 0 })))).code).toBe('LOYALTY_POINTS_MISMATCH');
  });

  it('accepts an amount equal to points x point value', async () => {
    const { svc, c } = withOrder(5000);
    await svc.redeem(tx, input({ points: 41, amount: 10.25 }));
    expect(c.pointsBalance).toBe(4959);
  });

  it('refuses when loyalty is switched off', async () => {
    const config = cfg();
    config.loyalty.enabled = false;
    const s = setup(config);
    const c = customer({ pointsBalance: 100 });
    s.repo.customers.push(c);
    s.repo.addOrder({ id: 'ord1', customerId: c.id });
    expect((await codeOf(s.svc.redeem(tx, input()))).code).toBe('LOYALTY_OVER_LIMIT');
  });

  it('two tills spending the same 48 points: one wins, the other gets INSUFFICIENT, balance never negative', async () => {
    const { svc, repo, c } = withOrder(48);
    repo.addOrder({ id: 'ord2', customerId: c.id, grandTotal: D(1000) });
    const results = await Promise.allSettled([svc.redeem(tx, input()), svc.redeem(tx, input({ orderId: 'ord2', paymentId: 'pay2' }))]);
    expect(results.map((r) => r.status).sort()).toEqual(['fulfilled', 'rejected']);
    expect(c.pointsBalance).toBe(8);
    expect(repo.ledgerRows.filter((l) => l.type === 'REDEEM')).toHaveLength(1);
  });

  it('the guarded debit is the authority: losing the race at the database turns into INSUFFICIENT', async () => {
    const { svc, repo } = withOrder(48);
    repo.forceChange = 0; // the balance was spent between our read and our update
    expect((await codeOf(svc.redeem(tx, input()))).code).toBe('LOYALTY_INSUFFICIENT');
    expect(repo.ledgerRows).toHaveLength(0);
  });
});

describe('onRefund: reversal', () => {
  /** Anita earns 19 on a 1000 bill with 40 points redeemed (balance 48 - 40 + 19 = 27). */
  function afterExitTest3() {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 48, lifetimeSpend: D(4000), visits: 1 });
    repo.customers.push(c);
    repo.ledgerRows.push({ id: 'l0', customerId: c.id, type: 'EARN', points: 48, orderId: 'older' });
    const o = repo.addOrder({ id: 'ord1', customerId: c.id, grandTotal: D(1000), status: 'PAID' });
    repo.items.set(o.id, [item(1000, false)]);
    return { svc, repo, c, o };
  }

  it('exit test 3: a full refund reverses both ledger lines; balance = ledger sum after earn, redeem, refund', async () => {
    const { svc, repo, c, o } = afterExitTest3();
    await svc.redeem(tx, { orderId: o.id, paymentId: 'p1', points: 40, amount: 10, amountDue: 1000, createdById: 'u1' });
    repo.payments.push({ orderId: o.id, amount: D(10), status: 'PAID', paymentMethod: 'LOYALTY' }, { orderId: o.id, amount: D(990), status: 'PAID', paymentMethod: 'CASH' });
    await svc.onOrderPaid(tx, o.id);
    expect(c.pointsBalance).toBe(27);
    expect(repo.ledgerSum(c.id)).toBe(c.pointsBalance);

    await svc.onRefund(tx, o.id, 1, 0);
    expect(c.pointsBalance).toBe(48 - 40 + 19 - 19 + 40); // 48
    expect(repo.ledgerSum(c.id)).toBe(c.pointsBalance);
    expect(repo.ledgerRows.filter((l) => l.type === 'REVERSE').map((l) => l.points).sort((a, b) => a - b)).toEqual([-19, 40]);
    expect(c.visits).toBe(2); // visits are kept
    expect(c.lifetimeSpend.toFixed(2)).toBe('4000.00'); // 4000 + 990 - 990
  });

  it('partial refunds add up: 50% then 100% reverse exactly the earned and redeemed totals once', async () => {
    const { svc, repo, c, o } = afterExitTest3();
    await svc.redeem(tx, { orderId: o.id, paymentId: 'p1', points: 40, amount: 10, amountDue: 1000, createdById: 'u1' });
    repo.payments.push({ orderId: o.id, amount: D(10), status: 'PAID', paymentMethod: 'LOYALTY' });
    await svc.onOrderPaid(tx, o.id);
    await svc.onRefund(tx, o.id, 0.5, 0);
    await svc.onRefund(tx, o.id, 1, 0.5);
    await svc.onRefund(tx, o.id, 1, 1); // a repeat changes nothing
    const rev = repo.ledgerRows.filter((l) => l.type === 'REVERSE');
    expect(rev.filter((l) => l.points < 0).reduce((s, l) => s + l.points, 0)).toBe(-19);
    expect(rev.filter((l) => l.points > 0).reduce((s, l) => s + l.points, 0)).toBe(40);
    expect(repo.ledgerSum(c.id)).toBe(c.pointsBalance);
  });

  it('never takes the balance below zero when the points were already spent', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 5 });
    repo.customers.push(c);
    const o = repo.addOrder({ id: 'ord1', customerId: c.id, grandTotal: D(1000) });
    repo.ledgerRows.push({ customerId: c.id, type: 'EARN', points: 20, orderId: o.id });
    await svc.onRefund(tx, o.id, 1, 0);
    expect(c.pointsBalance).toBe(0);
    expect(repo.ledgerRows[1]).toMatchObject({ type: 'REVERSE', points: -5 });
  });

  it('does nothing for an order without a customer', async () => {
    const { svc, repo } = setup();
    const o = repo.addOrder();
    await svc.onRefund(tx, o.id, 1, 0);
    expect(repo.ledgerRows).toHaveLength(0);
  });
});

describe('pointsBalance equals the ledger sum across earn, redeem and refund (plan section 5)', () => {
  it('holds step by step for the exit-test customer', async () => {
    const { svc, repo } = setup();
    const c = customer({ name: 'Anita P' });
    repo.customers.push(c);
    const check = () => expect(repo.ledgerSum(c.id)).toBe(c.pointsBalance);

    const first = paidOrder(repo, c.id, [[2400, false], [1600, true]]);
    await svc.onOrderPaid(tx, first.id); check(); // +48
    expect(c.pointsBalance).toBe(48);

    const second = repo.addOrder({ id: 'ord2', customerId: c.id, grandTotal: D(1000) });
    repo.items.set(second.id, [item(1000, false)]);
    await svc.redeem(tx, { orderId: second.id, paymentId: 'p', points: 40, amount: 10, amountDue: 1000, createdById: 'u1' }); check(); // -40
    repo.payments.push({ orderId: second.id, amount: D(10), status: 'PAID', paymentMethod: 'LOYALTY' });
    await svc.onOrderPaid(tx, second.id); check(); // +19
    expect(c.pointsBalance).toBe(27);

    await svc.adjustPoints(c.id, 100, 'Complaint goodwill', auth); check();
    await svc.onRefund(tx, second.id, 1, 0); check();
    expect(c.pointsBalance).toBe(48 + 100);
  });
});
