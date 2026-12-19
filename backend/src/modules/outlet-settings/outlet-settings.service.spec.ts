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

describe('OutletSettingsService UPI ID (Pay screen QR)', () => {
  it('keeps the UPI ID when the request leaves it out', async () => {
    const { service, repo } = setup({ invoicePrefix: 'INV' }, false);
    await service.update(dto('INV'), auth);
    const data = (repo.upsert.mock.calls[0] as unknown[])[1] as Record<string, unknown>;
    expect('upiId' in data).toBe(false);
    expect('upiPayeeName' in data).toBe(false);
  });

  it('trims a UPI ID and clears it when blank or null', async () => {
    const { service, repo } = setup({ invoicePrefix: 'INV' }, false);
    await service.update({ ...(dto('INV') as object), upiId: ' venue@okbank ', upiPayeeName: '  ' } as never, auth);
    const data = (repo.upsert.mock.calls[0] as unknown[])[1] as Record<string, unknown>;
    expect(data.upiId).toBe('venue@okbank');
    expect(data.upiPayeeName).toBeNull();
  });
});

describe('UPI_ID_PATTERN', () => {
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const { UPI_ID_PATTERN } = require('./dto/outlet-settings.dto');
  it('accepts handle@bank and refuses anything else', () => {
    expect(UPI_ID_PATTERN.test('venue@okhdfcbank')).toBe(true);
    expect(UPI_ID_PATTERN.test('the.hop-house_1@ybl')).toBe(true);
    expect(UPI_ID_PATTERN.test('venue')).toBe(false);
    expect(UPI_ID_PATTERN.test('venue@')).toBe(false);
    expect(UPI_ID_PATTERN.test('a b@okbank')).toBe(false);
  });
});
