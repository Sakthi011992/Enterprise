import 'reflect-metadata';
import { RequestMethod } from '@nestjs/common';
import { OrderReservationDepositController, ReservationsController } from './reservations.controller';
import { ReservationsPublicController } from './reservations-public.controller';

/** [method, path] of every route in definition order (Nest registers them in this order). */
function routes(ctrl: { prototype: object }): [RequestMethod, string][] {
  const proto = ctrl.prototype as Record<string, unknown>;
  return Object.getOwnPropertyNames(proto)
    .filter((n) => n !== 'constructor' && Reflect.getMetadata('path', proto[n] as object) !== undefined)
    .map((n) => [Reflect.getMetadata('method', proto[n] as object), Reflect.getMetadata('path', proto[n] as object)]);
}

describe('route layout', () => {
  it('the host controller has no GET by id, so `availability` and `config` are never shadowed', () => {
    const r = routes(ReservationsController);
    const gets = r.filter(([m]) => m === RequestMethod.GET).map(([, p]) => p);
    expect(gets).toEqual(['/', 'availability']);
    expect(r.filter(([m, p]) => m === RequestMethod.PATCH && p === ':id')).toHaveLength(1);
    expect(r.filter(([m]) => m === RequestMethod.POST).map(([, p]) => p)).toEqual([
      '/', ':id/confirm', ':id/seat', ':id/complete', ':id/cancel', ':id/no-show', ':id/deposit', ':id/remind',
    ]);
  });

  it('the public controller registers booking/... before :outletCode', () => {
    const r = routes(ReservationsPublicController).map(([m, p]) => `${RequestMethod[m]} ${p}`);
    expect(r).toEqual(['GET booking/:publicToken', 'POST booking/:publicToken/cancel', 'GET :outletCode', 'POST :outletCode']);
  });

  it('the order deposit lookup lives under orders/:id', () => {
    expect(Reflect.getMetadata('path', OrderReservationDepositController)).toBe('orders');
    expect(routes(OrderReservationDepositController)).toEqual([[RequestMethod.GET, ':id/reservation-deposit']]);
  });
});
