import { HttpException } from '@nestjs/common';
import { UpdateHrConfigDto } from './dto/hr-config.dto';
import { HrConfigService } from './hr-config.service';
import { DEFAULT_HR_CONFIG, hrWithDefaults } from './hr-config.types';

const auth = { tenantId: 't1', outletId: 'o1', userId: 'lena' };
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
  return { svc: new HrConfigService(repo), repo, row: () => row };
}

const fullDto = (over: Partial<UpdateHrConfigDto> = {}): UpdateHrConfigDto =>
  ({ ...JSON.parse(JSON.stringify(DEFAULT_HR_CONFIG)), ...over }) as UpdateHrConfigDto;

describe('HrConfigService', () => {
  it('returns the defaults when the outlet has no row', async () => {
    const { svc } = setup(null);
    expect(await svc.get('o1')).toEqual(DEFAULT_HR_CONFIG);
  });

  it('has the documented defaults', () => {
    const d = DEFAULT_HR_CONFIG;
    expect(d.roles.map((r) => [r.key, r.points, r.minPerDay])).toEqual([
      ['bartender', 1.2, 2],
      ['captain', 1.3, 1],
      ['chef', 1.2, 1],
      ['cashier', 1, 1],
      ['manager', 1, 1],
      ['waiter', 1, 2],
    ]);
    expect(d.leaveTypes.map((t) => [t.key, t.perYear])).toEqual([['casual', 8], ['sick', 6], ['earned', 12]]);
    expect(d).toMatchObject({
      leaveYearStartMonth: 1,
      weekStartsOn: 1,
      lateGraceMinutes: 5,
      absentAfterMinutes: 15,
      dailyOvertimeAfterHours: 9,
      weeklyOvertimeAfterHours: 48,
      publishViaWhatsapp: true,
    });
    expect(d.tips).toEqual({ method: 'HOURS_X_POINTS', houseSharePercentOfService: 20, includeCashTips: true });
  });

  it('merges a partial stored row over the defaults', async () => {
    const { svc } = setup({ config: { lateGraceMinutes: 10, tips: { houseSharePercentOfService: 30 } } });
    const v = await svc.get('o1');
    expect(v.lateGraceMinutes).toBe(10);
    expect(v.absentAfterMinutes).toBe(15);
    expect(v.tips).toEqual({ method: 'HOURS_X_POINTS', houseSharePercentOfService: 30, includeCashTips: true });
    expect(v.roles).toEqual(DEFAULT_HR_CONFIG.roles);
  });

  it('keeps stored roles and leave types, dropping malformed entries', () => {
    const v = hrWithDefaults({
      roles: [{ key: 'host', name: 'Host', points: 'x' }, { name: 'no key' }, 7],
      leaveTypes: [{ key: 'unpaid', name: 'Unpaid', perYear: 10, paid: false }],
      tips: { method: 'EQUAL' },
    });
    expect(v.roles).toEqual([{ key: 'host', name: 'Host', points: 1, minPerDay: 0 }]);
    expect(v.leaveTypes).toEqual([{ key: 'unpaid', name: 'Unpaid', perYear: 10, paid: false }]);
    expect(v.tips.method).toBe('EQUAL');
  });

  it('falls back on an unknown tip method and junk values', () => {
    expect(hrWithDefaults({ tips: { method: 'WEIRD' }, lateGraceMinutes: 'a', publishViaWhatsapp: 'no' })).toEqual(
      DEFAULT_HR_CONFIG,
    );
  });

  it('withDefaults tolerates junk and does not share default objects', () => {
    expect(hrWithDefaults(null)).toEqual(DEFAULT_HR_CONFIG);
    expect(hrWithDefaults('x')).toEqual(DEFAULT_HR_CONFIG);
    expect(hrWithDefaults([])).toEqual(DEFAULT_HR_CONFIG);
    const v = hrWithDefaults(null);
    v.roles[0].points = 99;
    v.tips.method = 'EQUAL';
    expect(DEFAULT_HR_CONFIG.roles[0].points).toBe(1.2);
    expect(DEFAULT_HR_CONFIG.tips.method).toBe('HOURS_X_POINTS');
  });

  it('saves a valid update, trims names, stores it and busts the cache', async () => {
    const { svc, repo, row } = setup(null);
    await svc.get('o1');
    const out = await svc.update(fullDto({ lateGraceMinutes: 7, roles: [{ key: 'host', name: ' Host ', points: 1.1, minPerDay: 1 }] }), auth);
    expect(out.lateGraceMinutes).toBe(7);
    expect(out.roles).toEqual([{ key: 'host', name: 'Host', points: 1.1, minPerDay: 1 }]);
    expect(out.weekStartsOn).toBe(1);
    expect(repo.upsert).toHaveBeenCalledWith('t1', 'o1', expect.any(Object), 'lena');
    expect(row().config.lateGraceMinutes).toBe(7);
    expect((await svc.get('o1')).lateGraceMinutes).toBe(7);
  });

  it('rejects duplicate or blank keys and names', async () => {
    const { svc } = setup(null);
    const role = { key: 'a', name: 'A', points: 1, minPerDay: 0 };
    expect(await codeOf(svc.update(fullDto({ roles: [role, { ...role, name: 'B' }] }), auth))).toEqual({ status: 400, code: 'HR_CONFIG_INVALID' });
    expect(await codeOf(svc.update(fullDto({ roles: [{ ...role, name: '  ' }] }), auth))).toEqual({ status: 400, code: 'HR_CONFIG_INVALID' });
    const t = { key: 'a', name: 'A', perYear: 1, paid: true };
    expect(await codeOf(svc.update(fullDto({ leaveTypes: [t, t] }), auth))).toEqual({ status: 400, code: 'HR_CONFIG_INVALID' });
    expect(await codeOf(svc.update(fullDto({ leaveTypes: [{ ...t, name: ' ' }] }), auth))).toEqual({ status: 400, code: 'HR_CONFIG_INVALID' });
  });

  it('rejects absent-after below the late grace', async () => {
    const { svc, repo } = setup(null);
    expect(await codeOf(svc.update(fullDto({ lateGraceMinutes: 20, absentAfterMinutes: 10 }), auth))).toEqual({ status: 400, code: 'HR_CONFIG_INVALID' });
    expect(repo.upsert).not.toHaveBeenCalled();
  });
});
