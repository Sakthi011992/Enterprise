import { NotFoundException } from '@nestjs/common';
import { QueueController } from './queue.controller';
import { QueueMonitorAccessGuard } from './queue-monitor-access.guard';
import { auth, codeOf } from './queue-test-kit';

function controller(withInbound = true) {
  const queue: any = {};
  const monitor: any = { view: jest.fn(async () => ({ outletName: 'x' })) };
  const inbound = { handle: jest.fn(async () => ({ handled: 'LATE' as const, entryId: 'e1' })) };
  return { c: new QueueController(queue, monitor, withInbound ? inbound : undefined), inbound, monitor };
}

describe('POST /queue/dev/inbound', () => {
  const env = { ...process.env };
  afterEach(() => {
    process.env = { ...env };
  });

  it('simulates a reply with the log driver outside production', async () => {
    delete process.env.WHATSAPP_DRIVER;
    process.env.NODE_ENV = 'test';
    const { c, inbound } = controller();
    expect(await c.devInbound({ phone: '98765 43210', text: '5 MIN' })).toEqual({ handled: 'LATE' as const, entryId: 'e1' });
    expect(inbound.handle).toHaveBeenCalledWith('+919876543210', '5 MIN');
  });

  it('is 404 in production', async () => {
    process.env.NODE_ENV = 'production';
    const { c, inbound } = controller();
    await expect(c.devInbound({ phone: '9876543210', text: 'STATUS' })).rejects.toBeInstanceOf(NotFoundException);
    expect(inbound.handle).not.toHaveBeenCalled();
  });

  it('is 404 with the meta driver', async () => {
    process.env.WHATSAPP_DRIVER = 'meta';
    const { c } = controller();
    await expect(c.devInbound({ phone: '9876543210', text: 'STATUS' })).rejects.toBeInstanceOf(NotFoundException);
  });

  it('PHONE_INVALID for a bad number, 501 when the inbound handler is not wired', async () => {
    process.env.NODE_ENV = 'test';
    expect(await codeOf(controller().c.devInbound({ phone: 'abc', text: 'x' }))).toMatchObject({ status: 400, code: 'PHONE_INVALID' });
    expect(await codeOf(controller(false).c.devInbound({ phone: '9876543210', text: 'x' }))).toMatchObject({ status: 501 });
  });
});

describe('GET /queue/monitor', () => {
  it('passes the device key and ignores the user when a key is sent', async () => {
    const { c, monitor } = controller();
    await c.monitorView('tv-key', auth);
    expect(monitor.view).toHaveBeenCalledWith('tv-key', undefined);
    await c.monitorView(undefined, auth);
    expect(monitor.view).toHaveBeenLastCalledWith(undefined, auth);
  });
});

describe('QueueMonitorAccessGuard', () => {
  afterEach(() => jest.restoreAllMocks());

  const ctx = (headers: any, user?: any) => ({ switchToHttp: () => ({ getRequest: () => ({ headers, user }) }) }) as any;

  it('lets a device-key request through (the service authenticates the device)', async () => {
    const guard = new QueueMonitorAccessGuard({} as any);
    await expect(guard.canActivate(ctx({ 'x-device-key': 'abc' }))).resolves.toBe(true);
  });

  it('with a JWT user, requires guests.queue VIEW', async () => {
    const permissions: any = { check: jest.fn((_u: any, _k: string, min: string) => min === 'VIEW') };
    const guard = new QueueMonitorAccessGuard(permissions);
    jest.spyOn(Object.getPrototypeOf(QueueMonitorAccessGuard.prototype), 'canActivate').mockResolvedValue(true as never);
    await expect(guard.canActivate(ctx({}, auth))).resolves.toBe(true);
    expect(permissions.check).toHaveBeenCalledWith(auth, 'guests.queue', 'VIEW');

    permissions.check.mockReturnValue(false);
    expect(await codeOf(guard.canActivate(ctx({}, auth)))).toMatchObject({ status: 403, code: 'PERMISSION_DENIED' });
  });
});
