import { HttpException } from '@nestjs/common';
import { UpdateReservationConfigDto } from './dto/reservation-config.dto';
import { ReservationConfigService } from './reservation-config.service';
import { DEFAULT_RESERVATION_CONFIG, reservationWithDefaults } from './reservation-config.types';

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
  return { svc: new ReservationConfigService(repo), repo, row: () => row };
}

const fullDto = (over: Partial<UpdateReservationConfigDto> = {}): UpdateReservationConfigDto =>
  ({ ...JSON.parse(JSON.stringify(DEFAULT_RESERVATION_CONFIG)), ...over }) as UpdateReservationConfigDto;

describe('ReservationConfigService', () => {
  it('returns the defaults when the outlet has no row', async () => {
    const { svc } = setup(null);
    expect(await svc.get('o1')).toEqual(DEFAULT_RESERVATION_CONFIG);
  });

  it('has the documented defaults', () => {
    const d = DEFAULT_RESERVATION_CONFIG;
    expect(d).toMatchObject({ onlineBooking: false, slotMinutes: 30, durationMinutes: 120, holdMinutes: 15 });
    expect(d.openingHours).toHaveLength(7);
    expect(d.openingHours[3]).toEqual({ day: 3, open: '18:00', close: '01:00' });
  });

  it('merges a partial stored row over the defaults', async () => {
    const { svc } = setup({ config: { onlineBooking: true, maxPartyOnline: 12 } });
    const v = await svc.get('o1');
    expect(v).toMatchObject({ onlineBooking: true, maxPartyOnline: 12, slotMinutes: 30, depositFromParty: 6 });
    expect(v.openingHours).toEqual(DEFAULT_RESERVATION_CONFIG.openingHours);
  });

  it('keeps stored opening hours', () => {
    const hours = [{ day: 5, open: '12:00', close: '23:00' }];
    expect(reservationWithDefaults({ openingHours: hours }).openingHours).toEqual(hours);
  });

  it('withDefaults tolerates junk and does not share default objects', () => {
    expect(reservationWithDefaults(null)).toEqual(DEFAULT_RESERVATION_CONFIG);
    expect(reservationWithDefaults('x')).toEqual(DEFAULT_RESERVATION_CONFIG);
    expect(reservationWithDefaults([])).toEqual(DEFAULT_RESERVATION_CONFIG);
    const v = reservationWithDefaults(null);
    v.openingHours[0].open = '09:00';
    expect(DEFAULT_RESERVATION_CONFIG.openingHours[0].open).toBe('18:00');
  });

  it('caches reads for a short time and invalidates on save', async () => {
    const { svc, repo } = setup(null);
    await svc.get('o1');
    await svc.get('o1');
    expect(repo.find).toHaveBeenCalledTimes(1);
    await svc.update(fullDto({ onlineBooking: true }), auth);
    expect((await svc.get('o1')).onlineBooking).toBe(true);
    expect(repo.find).toHaveBeenCalledTimes(2);
  });

  it('PUT saves the full object and records who saved it', async () => {
    const { svc, repo, row } = setup(null);
    const v = await svc.update(fullDto({ slotMinutes: 15, holdMinutes: 10, autoNoShowAfterMinutes: 25 }), auth);
    expect(v).toMatchObject({ slotMinutes: 15, holdMinutes: 10, autoNoShowAfterMinutes: 25 });
    expect(repo.upsert).toHaveBeenCalledWith('t1', 'o1', v, 'admin');
    expect(row().config).toEqual(v);
  });

  it('falls back to a null updater', async () => {
    const { svc, repo } = setup(null);
    await svc.update(fullDto(), { tenantId: 't1', outletId: 'o1', userId: undefined as any });
    expect(repo.upsert).toHaveBeenCalledWith('t1', 'o1', expect.anything(), null);
  });

  it('allows auto no-show 0 (off) and equal to the hold time', async () => {
    const { svc } = setup(null);
    expect((await svc.update(fullDto({ autoNoShowAfterMinutes: 0 }), auth)).autoNoShowAfterMinutes).toBe(0);
    expect((await svc.update(fullDto({ holdMinutes: 20, autoNoShowAfterMinutes: 20 }), auth)).autoNoShowAfterMinutes).toBe(20);
  });

  it('rejects auto no-show below the hold time', async () => {
    const { svc, repo } = setup(null);
    expect(await codeOf(svc.update(fullDto({ holdMinutes: 20, autoNoShowAfterMinutes: 10 }), auth))).toEqual({
      status: 400,
      code: 'RESERVATION_CONFIG_INVALID',
    });
    expect(repo.upsert).not.toHaveBeenCalled();
  });

  it('rejects a repeated weekday and equal open/close', async () => {
    const { svc } = setup(null);
    const dup = [{ day: 1, open: '18:00', close: '23:00' }, { day: 1, open: '12:00', close: '15:00' }] as any;
    expect(await codeOf(svc.update(fullDto({ openingHours: dup }), auth))).toEqual({
      status: 400,
      code: 'RESERVATION_CONFIG_INVALID',
    });
    const same = [{ day: 1, open: '18:00', close: '18:00' }] as any;
    expect(await codeOf(svc.update(fullDto({ openingHours: same }), auth))).toEqual({
      status: 400,
      code: 'RESERVATION_CONFIG_INVALID',
    });
  });

  it('accepts an empty opening-hours list (closed every day)', async () => {
    const { svc } = setup(null);
    expect((await svc.update(fullDto({ openingHours: [] }), auth)).openingHours).toEqual([]);
  });
});
