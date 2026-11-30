import { HttpException } from '@nestjs/common';
import { CrmConfigService } from './crm-config.service';
import { DEFAULT_CRM_CONFIG, crmWithDefaults } from './crm-config.types';
import { UpdateCrmConfigDto } from './dto/crm-config.dto';

const auth = { tenantId: 't1', userId: 'admin' };
const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return { status: (e as HttpException).getStatus(), code: ((e as HttpException).getResponse() as any).code };
  }
  throw new Error('expected failure');
};

function setup(initial: any = null) {
  let row: any = initial;
  const repo: any = {
    find: jest.fn(async () => row),
    upsert: jest.fn(async (_t: string, config: any, updatedById: string) => {
      row = { tenantId: 't1', config, updatedById, updatedAt: new Date() };
      return row;
    }),
  };
  return { svc: new CrmConfigService(repo), repo, row: () => row };
}

const fullDto = (mutate: (d: any) => void = () => undefined): UpdateCrmConfigDto => {
  const d = JSON.parse(JSON.stringify(DEFAULT_CRM_CONFIG));
  mutate(d);
  return d as UpdateCrmConfigDto;
};

describe('CrmConfigService', () => {
  it('returns the defaults when the tenant has no row', async () => {
    const { svc } = setup(null);
    expect(await svc.get('t1')).toEqual(DEFAULT_CRM_CONFIG);
  });

  it('merges a partial stored row over the defaults', async () => {
    const { svc } = setup({ config: { loyalty: { earnPointsPer100: 5 }, segments: {} } });
    const v = await svc.get('t1');
    expect(v.loyalty.earnPointsPer100).toBe(5);
    expect(v.loyalty.pointValue).toBe(0.25);
    expect(v.loyalty.tiers).toEqual(DEFAULT_CRM_CONFIG.loyalty.tiers);
    expect(v.segments.lapsedDays).toBe(60);
  });

  it('keeps stored tiers and ignores an empty tier list', () => {
    const custom = [{ key: 'A', name: 'A', minLifetimeSpend: 0, multiplier: 1 }];
    expect(crmWithDefaults({ loyalty: { tiers: custom } }).loyalty.tiers).toEqual(custom);
    expect(crmWithDefaults({ loyalty: { tiers: [] } }).loyalty.tiers).toEqual(DEFAULT_CRM_CONFIG.loyalty.tiers);
  });

  it('withDefaults tolerates junk', () => {
    expect(crmWithDefaults(null)).toEqual(DEFAULT_CRM_CONFIG);
    expect(crmWithDefaults('x')).toEqual(DEFAULT_CRM_CONFIG);
    expect(crmWithDefaults({ loyalty: [] })).toEqual(DEFAULT_CRM_CONFIG);
  });

  it('does not share default objects with callers', () => {
    const v = crmWithDefaults(null);
    v.loyalty.tiers[0].name = 'changed';
    expect(DEFAULT_CRM_CONFIG.loyalty.tiers[0].name).toBe('Member');
  });

  it('caches reads for a short time and invalidates on save', async () => {
    const { svc, repo } = setup(null);
    await svc.get('t1');
    await svc.get('t1');
    expect(repo.find).toHaveBeenCalledTimes(1);
    await svc.update(fullDto((d) => (d.loyalty.earnPointsPer100 = 3)), auth);
    expect((await svc.get('t1')).loyalty.earnPointsPer100).toBe(3);
    expect(repo.find).toHaveBeenCalledTimes(2);
  });

  it('PUT saves the full object and records who saved it', async () => {
    const { svc, repo, row } = setup(null);
    const v = await svc.update(fullDto((d) => (d.segments.lapsedDays = 90)), auth);
    expect(v.segments.lapsedDays).toBe(90);
    expect(repo.upsert).toHaveBeenCalledWith('t1', v, 'admin');
    expect(row().config).toEqual(v);
  });

  it('falls back to a null updater', async () => {
    const { svc, repo } = setup(null);
    await svc.update(fullDto(), { tenantId: 't1', userId: undefined as any });
    expect(repo.upsert).toHaveBeenCalledWith('t1', expect.anything(), null);
  });

  it('rejects a first tier that does not start at 0', async () => {
    const { svc, repo } = setup(null);
    expect(await codeOf(svc.update(fullDto((d) => (d.loyalty.tiers[0].minLifetimeSpend = 100)), auth))).toEqual({
      status: 400,
      code: 'CRM_CONFIG_INVALID',
    });
    expect(repo.upsert).not.toHaveBeenCalled();
  });

  it('rejects duplicate tier keys', async () => {
    const { svc } = setup(null);
    expect(await codeOf(svc.update(fullDto((d) => (d.loyalty.tiers[1].key = 'MEMBER')), auth))).toEqual({
      status: 400,
      code: 'CRM_CONFIG_INVALID',
    });
  });

  it('rejects tiers that are not strictly ascending', async () => {
    const { svc } = setup(null);
    expect(await codeOf(svc.update(fullDto((d) => (d.loyalty.tiers[2].minLifetimeSpend = 50000)), auth))).toEqual({
      status: 400,
      code: 'CRM_CONFIG_INVALID',
    });
  });

  it('accepts a single tier', async () => {
    const { svc } = setup(null);
    const v = await svc.update(fullDto((d) => (d.loyalty.tiers = [d.loyalty.tiers[0]])), auth);
    expect(v.loyalty.tiers).toHaveLength(1);
  });
});
