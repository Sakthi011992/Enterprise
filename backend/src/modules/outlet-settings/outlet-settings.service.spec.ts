import { Prisma } from '@prisma/client';
import type { AuthUser } from '../../common/decorators/current-user.decorator';
import { OutletSettingsService } from './outlet-settings.service';

const auth = { userId: 'u1', tenantId: 't1', outletId: 'roof', permissions: {} } as unknown as AuthUser;
const dto = (invoicePrefix: string) =>
  ({ serviceChargePercent: 5, serviceChargeTypes: ['DINE_IN'], roundingMode: 'NEAREST_1', orderPrefix: 'A', invoicePrefix }) as never;

function setup(current: { invoicePrefix: string } | null, taken: boolean) {
  const repo = {
    find: jest.fn(async () => (current ? { ...current, serviceChargePercent: new Prisma.Decimal(0) } : null)),
    prefixTaken: jest.fn(async () => taken),
    upsert: jest.fn(async () => undefined),
  };
  return { service: new OutletSettingsService(repo as never), repo };
}

describe('OutletSettingsService.update invoice prefix', () => {
  it('refuses a prefix another outlet uses with INVOICE_PREFIX_TAKEN', async () => {
    const { service, repo } = setup({ invoicePrefix: 'RTB' }, true);
    await expect(service.update(dto('INV'), auth)).rejects.toMatchObject({ status: 409, response: { code: 'INVOICE_PREFIX_TAKEN' } });
    expect(repo.prefixTaken).toHaveBeenCalledWith('t1', 'INV', 'roof');
    expect(repo.upsert).not.toHaveBeenCalled();
  });

  it('saves a free prefix', async () => {
    const { service, repo } = setup({ invoicePrefix: 'RTB' }, false);
    await service.update(dto('ROOF'), auth);
    expect(repo.upsert).toHaveBeenCalled();
  });

  it('does not check when the prefix is unchanged (legacy shared prefixes can still save)', async () => {
    const { service, repo } = setup({ invoicePrefix: 'INV' }, true);
    await service.update(dto('INV'), auth);
    expect(repo.prefixTaken).not.toHaveBeenCalled();
    expect(repo.upsert).toHaveBeenCalled();
  });

  it('treats a missing settings row as the default prefix INV', async () => {
    const { service, repo } = setup(null, true);
    await service.update(dto('INV'), auth);
    expect(repo.prefixTaken).not.toHaveBeenCalled();
  });
});
