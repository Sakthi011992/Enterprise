import { Prisma } from '@prisma/client';
import { StockLedgerRepository } from './stock-ledger.repository';
import { MovementContext, StockLedgerService } from './stock-ledger.service';

const D = (v: string | number) => new Prisma.Decimal(v);
const TX = {} as unknown as Prisma.TransactionClient;
const CTX = (): MovementContext => ({ tenantId: 't1', outletId: 'ck', userId: 'u1', now: new Date('2026-11-25T10:00:00Z'), events: [] });

/** Minimal in-memory repository for the Phase 9 movement types (PRODUCTION_IN/OUT, TRANSFER_IN with a cost). */
class FakeRepo {
  items = new Map<string, { id: string; name: string; avgCost: Prisma.Decimal }>();
  levels = new Map<string, { onHand: Prisma.Decimal; parLevel: Prisma.Decimal }>();
  movements: any[] = [];
  async findItem(_tx: unknown, id: string) {
    const i = this.items.get(id);
    return i ? { ...i } : null;
  }
  async findLocation(_tx: unknown, id: string) {
    return { id, outletId: id.startsWith('ck') ? 'ck' : 'roof', name: id, isActive: true, stations: [], isDefaultSales: false };
  }
  async totalOnHand(_tx: unknown, _t: string, item: string) {
    let sum = D(0);
    for (const [k, v] of this.levels) if (k.endsWith(`|${item}`)) sum = sum.plus(v.onHand);
    return sum;
  }
  async setAvgCost(_tx: unknown, id: string, avgCost: Prisma.Decimal) {
    this.items.get(id)!.avgCost = avgCost;
  }
  async addToLevel(_tx: unknown, loc: string, item: string, delta: Prisma.Decimal) {
    const k = `${loc}|${item}`;
    const cur = this.levels.get(k) ?? { onHand: D(0), parLevel: D(0) };
    const next = { onHand: cur.onHand.plus(delta), parLevel: cur.parLevel };
    this.levels.set(k, next);
    return { ...next };
  }
  async createMovement(_tx: unknown, data: any) {
    this.movements.push(data);
    return data;
  }
  async outletTimezone() {
    return 'Asia/Kolkata';
  }
  async auto86ProductsUsing() {
    return [] as string[];
  }
  async createNotification() {
    return undefined;
  }
}

function setup() {
  const repo = new FakeRepo();
  repo.items.set('gravy', { id: 'gravy', name: 'Gravy base', avgCost: D('0.15') });
  repo.items.set('onion', { id: 'onion', name: 'Onion', avgCost: D('0.03') });
  repo.levels.set('ck-prod|gravy', { onHand: D(10000), parLevel: D(0) });
  repo.levels.set('ck-prod|onion', { onHand: D(20000), parLevel: D(0) });
  return { repo, svc: new StockLedgerService(repo as unknown as StockLedgerRepository) };
}

describe('StockLedgerService production and indent movements', () => {
  it('PRODUCTION_IN moves the weighted average like a receipt (10 kg at 0.15 + 10 kg at 0.21 = 0.18)', async () => {
    const { repo, svc } = setup();
    await svc.post(TX, CTX(), [
      { locationId: 'ck-prod', stockItemId: 'gravy', type: 'PRODUCTION_IN', qty: D(10000), unitCost: D('0.21'), refType: 'PRODUCTION', refId: 'b1' },
    ]);
    expect(repo.items.get('gravy')!.avgCost.toString()).toBe('0.18');
    expect(repo.levels.get('ck-prod|gravy')!.onHand.toString()).toBe('20000');
    expect(repo.movements[0]).toMatchObject({ type: 'PRODUCTION_IN', outletId: 'ck', refType: 'PRODUCTION' });
    expect(repo.movements[0].unitCost.toString()).toBe('0.21');
  });

  it('PRODUCTION_IN needs a unit cost', async () => {
    const { svc } = setup();
    await expect(
      svc.post(TX, CTX(), [{ locationId: 'ck-prod', stockItemId: 'gravy', type: 'PRODUCTION_IN', qty: D(10) }]),
    ).rejects.toMatchObject({ response: { code: 'UNIT_COST_REQUIRED' } });
  });

  it('PRODUCTION_OUT consumes at the average cost and leaves it alone', async () => {
    const { repo, svc } = setup();
    await svc.post(TX, CTX(), [
      { locationId: 'ck-prod', stockItemId: 'onion', type: 'PRODUCTION_OUT', qty: D(6000).neg(), refType: 'PRODUCTION', refId: 'b1' },
    ]);
    expect(repo.items.get('onion')!.avgCost.toString()).toBe('0.03');
    expect(repo.levels.get('ck-prod|onion')!.onHand.toString()).toBe('14000');
    expect(repo.movements[0].unitCost.toString()).toBe('0.03');
  });

  it('TRANSFER_IN with a unit cost keeps the sender cost and does not move the average', async () => {
    const { repo, svc } = setup();
    const ctx = { ...CTX(), outletId: 'roof' };
    await svc.post(TX, ctx, [
      { locationId: 'roof-kit', stockItemId: 'gravy', type: 'TRANSFER_IN', qty: D(6000), unitCost: D('0.18'), refType: 'INDENT', refId: 'i1' },
    ]);
    expect(repo.items.get('gravy')!.avgCost.toString()).toBe('0.15');
    expect(repo.movements[0].unitCost.toString()).toBe('0.18');
    expect(repo.levels.get('roof-kit|gravy')!.onHand.toString()).toBe('6000');
  });

  it('TRANSFER_IN without a unit cost still uses the average', async () => {
    const { repo, svc } = setup();
    await svc.post(TX, { ...CTX(), outletId: 'roof' }, [
      { locationId: 'roof-kit', stockItemId: 'gravy', type: 'TRANSFER_IN', qty: D(1) },
    ]);
    expect(repo.movements[0].unitCost.toString()).toBe('0.15');
  });
});
