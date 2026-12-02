import { AccountingHooks } from './accounting-hooks';

const tx = {} as any;

describe('AccountingHooks', () => {
  it('is a no-op until bound', async () => {
    const h = new AccountingHooks();
    expect(h.isBound).toBe(false);
    await expect(h.assertOpen('o1', '2026-11-20')).resolves.toBeUndefined();
    await expect(h.assertOpenAt('o1', new Date())).resolves.toBeUndefined();
    await expect(h.onGrnPosted(tx, 'g1')).resolves.toBeUndefined();
    await expect(h.onDebitNote(tx, 'd1')).resolves.toBeUndefined();
    await expect(h.onHouseCharge(tx, { orderId: 'o', paymentId: 'p', customerId: 'c', amount: 1 as any })).resolves.toBeUndefined();
    expect(await h.onDayLocked(tx, 'dc1')).toEqual({ journalId: null, cogsJournalId: null, wastageJournalId: null, warnings: [] });
  });

  it('forwards to the bound handlers; assertOpenAt skips a missing outlet', async () => {
    const h = new AccountingHooks();
    const m = {
      assertOpen: jest.fn(async () => undefined),
      assertOpenAt: jest.fn(async () => undefined),
      onGrnPosted: jest.fn(async () => undefined),
      onDebitNote: jest.fn(async () => undefined),
      onDayLocked: jest.fn(async () => ({ journalId: 'j', cogsJournalId: null, wastageJournalId: null, warnings: [] })),
    };
    h.bind(m);
    const at = new Date();
    await h.assertOpen('o1', '2026-11-20');
    await h.assertOpenAt('o1', at);
    await h.assertOpenAt(null, at);
    await h.onGrnPosted(tx, 'g1');
    await h.onDebitNote(tx, 'd1');
    expect((await h.onDayLocked(tx, 'dc1')).journalId).toBe('j');
    expect(m.assertOpen).toHaveBeenCalledWith('o1', '2026-11-20');
    expect(m.assertOpenAt).toHaveBeenCalledTimes(1);
    expect(m.onGrnPosted).toHaveBeenCalledWith(tx, 'g1');
  });

  it('delegates onHouseCharge to the house-account poster (constructor or bind)', async () => {
    const poster = { onHouseCharge: jest.fn(async () => undefined) };
    const args = { orderId: 'o', paymentId: 'p', customerId: 'c', amount: 5 as any };
    await new AccountingHooks(poster as any).onHouseCharge(tx, args);
    const h = new AccountingHooks();
    h.bindHouseAccountPoster(poster as any);
    await h.onHouseCharge(tx, args);
    expect(poster.onHouseCharge).toHaveBeenCalledTimes(2);
  });
});
