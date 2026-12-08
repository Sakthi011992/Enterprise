import { EventEmitter } from 'events';
import { JsonLogger, parseLogLevel } from './json-logger';
import { metrics } from './metrics';
import { requestLogMiddleware } from './request-log.middleware';
import { requestStats } from '../../modules/diagnostics/request-stats';

function capture(level: any = 'log') {
  const lines: string[] = [];
  const logger = new JsonLogger(level, (l) => lines.push(l), () => new Date('2026-12-08T10:00:00Z'));
  return { logger, lines };
}

describe('JsonLogger', () => {
  it('writes one JSON object per line with level, time and msg', () => {
    const { logger, lines } = capture();
    logger.log('hello', 'Ctx');
    expect(JSON.parse(lines[0])).toEqual({ level: 'info', time: '2026-12-08T10:00:00.000Z', msg: 'hello', ctx: 'Ctx' });
  });

  it('never lets a known phone, e-mail, card or token through', () => {
    const { logger, lines } = capture();
    const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcDEF123_-';
    logger.warn(`phone 9876543210 mail a@b.com card 4111111111111111 jwt ${jwt} password=hunter2`);
    logger.line('log', 'request', { customerPhone: '9876543210', note: 'a@b.com' });
    const all = lines.join('\n');
    for (const s of ['9876543210', 'a@b.com', '4111111111111111', jwt, 'hunter2']) expect(all).not.toContain(s);
    expect(all).toContain('••••3210');
  });

  it('honours the level and the error stack', () => {
    const { logger, lines } = capture('warn');
    logger.log('skipped');
    logger.debug('skipped');
    logger.error('bad', 'stack-here', 'Ctx');
    expect(lines).toHaveLength(1);
    expect(JSON.parse(lines[0])).toMatchObject({ level: 'error', msg: 'bad', stack: 'stack-here', ctx: 'Ctx' });
    expect(parseLogLevel('DEBUG')).toBe('debug');
    expect(parseLogLevel(undefined)).toBe('log');
  });
});

describe('requestLogMiddleware', () => {
  it('sets a request id, logs one masked line and feeds metrics and per-tenant counts', () => {
    metrics.reset();
    requestStats.reset();
    const { logger, lines } = capture();
    let t = 1_000;
    const mw = requestLogMiddleware(logger, () => (t += 5));
    const res: any = new EventEmitter();
    res.statusCode = 201;
    res.setHeader = jest.fn();
    const req: any = {
      headers: { 'x-request-id': 'req-12345678' },
      method: 'POST',
      baseUrl: '/api/v1/orders',
      route: { path: '/:id' },
      user: { tenantId: 't1', outletId: 'o1', userId: 'u1' },
    };
    const next = jest.fn();
    mw(req, res, next);
    expect(next).toHaveBeenCalled();
    expect(req.requestId).toBe('req-12345678');
    expect(res.setHeader).toHaveBeenCalledWith('X-Request-Id', 'req-12345678');
    res.emit('finish');
    expect(lines).toHaveLength(1);
    const line = JSON.parse(lines[0]);
    expect(line).toMatchObject({ level: 'info', msg: 'request', requestId: 'req-12345678', tenantId: 't1', outletId: 'o1', method: 'POST', route: '/api/v1/orders/:id', status: 201, durationMs: 5 });
    expect(line.userHash).toMatch(/^[0-9a-f]{12}$/);
    expect(line.userHash).not.toContain('u1');
    expect(metrics.value('http_requests_total', { route: '/api/v1/orders/:id', status: 201 })).toBe(1);
    expect(requestStats.window('t1', new Date(t), 60_000)).toBe(1);
  });

  it('replaces a malformed request id', () => {
    const { logger } = capture();
    const mw = requestLogMiddleware(logger);
    const res: any = new EventEmitter();
    res.setHeader = jest.fn();
    const req: any = { headers: { 'x-request-id': 'bad id!' }, method: 'GET' };
    mw(req, res, jest.fn());
    expect(req.requestId).not.toBe('bad id!');
    expect(req.requestId).toMatch(/^[0-9a-f-]{36}$/);
  });
});
