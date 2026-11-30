import { HttpException } from '@nestjs/common';
import { QueueConfigService } from './queue-config.service';
import { DEFAULT_QUEUE_CONFIG, withDefaults } from './queue-config.types';
import { UpdateQueueConfigDto } from './dto/queue-config.dto';

const auth = { tenantId: 't1', outletId: 'o1', userId: 'admin' };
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
    upsert: jest.fn(async (_t: string, _o: string, config: any, updatedById: string) => {
      row = { outletId: 'o1', tenantId: 't1', config, updatedById, updatedAt: new Date() };
      return row;
    }),
  };
  return { svc: new QueueConfigService(repo), repo, row: () => row };
}

const fullDto = (over: Partial<UpdateQueueConfigDto> = {}): UpdateQueueConfigDto => ({
  ...(JSON.parse(JSON.stringify(DEFAULT_QUEUE_CONFIG)) as UpdateQueueConfigDto),
  ...over,
});

describe('QueueConfigService', () => {
  it('returns the defaults when the outlet has no row', async () => {
    const { svc } = setup(null);
    expect(await svc.get('o1')).toEqual(DEFAULT_QUEUE_CONFIG);
  });

  it('merges a partial stored row over the defaults, including nested objects', async () => {
    const { svc } = setup({ config: { selfJoin: true, graceMinutes: 15, whatsapp: {}, monitor: { promo: ['x'] } } });
    const v = await svc.get('o1');
    expect(v).toMatchObject({ selfJoin: true, graceMinutes: 15, paused: false, defaultLocale: 'en' });
    expect(v.whatsapp).toEqual({ enabled: true });
    expect(v.monitor).toEqual({ languages: ['en', 'ta', 'hi'], promo: ['x'] });
  });

  it('withDefaults tolerates junk', () => {
    expect(withDefaults(null)).toEqual(DEFAULT_QUEUE_CONFIG);
    expect(withDefaults('x')).toEqual(DEFAULT_QUEUE_CONFIG);
  });

  it('caches reads for a short time and invalidates on save', async () => {
    const { svc, repo } = setup(null);
    await svc.get('o1');
    await svc.get('o1');
    expect(repo.find).toHaveBeenCalledTimes(1);
    await svc.update(fullDto({ selfJoin: true }), auth);
    expect((await svc.get('o1')).selfJoin).toBe(true);
    expect(repo.find).toHaveBeenCalledTimes(2);
  });

  it('PUT saves the full object and records who saved it', async () => {
    const { svc, repo, row } = setup(null);
    const v = await svc.update(
      fullDto({ selfJoin: true, graceMinutes: 12, autoNoShowAfterMinutes: 30, minFillRatio: 0.6, defaultLocale: 'ta' }),
      auth,
    );
    expect(v).toMatchObject({ selfJoin: true, graceMinutes: 12, autoNoShowAfterMinutes: 30, minFillRatio: 0.6, defaultLocale: 'ta' });
    expect(repo.upsert).toHaveBeenCalledWith('t1', 'o1', v, 'admin');
    expect(row().config).toEqual(v);
  });

  it('allows auto no-show 0 (off) and equal to the grace period', async () => {
    const { svc } = setup(null);
    expect((await svc.update(fullDto({ autoNoShowAfterMinutes: 0 }), auth)).autoNoShowAfterMinutes).toBe(0);
    expect((await svc.update(fullDto({ graceMinutes: 10, autoNoShowAfterMinutes: 10 }), auth)).autoNoShowAfterMinutes).toBe(10);
  });

  it('rejects auto no-show below the grace period', async () => {
    const { svc, repo } = setup(null);
    expect(await codeOf(svc.update(fullDto({ graceMinutes: 15, autoNoShowAfterMinutes: 10 }), auth))).toEqual({
      status: 400,
      code: 'QUEUE_CONFIG_INVALID',
    });
    expect(repo.upsert).not.toHaveBeenCalled();
  });

  it('pause keeps the other settings and falls back to a null updater', async () => {
    const { svc, repo } = setup({ config: { ...DEFAULT_QUEUE_CONFIG, selfJoin: true } });
    const v = await svc.setPaused(true, { tenantId: 't1', outletId: 'o1', userId: undefined as any });
    expect(v).toMatchObject({ paused: true, selfJoin: true });
    expect(repo.upsert).toHaveBeenCalledWith('t1', 'o1', v, null);
    expect((await svc.setPaused(false, auth)).paused).toBe(false);
  });
});
