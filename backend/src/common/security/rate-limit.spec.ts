/** Rate limits: generous for all routes, strict for sign-in routes. Security hardening (Dec 2026). */
import { Controller, Get, INestApplication, Post } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { Test } from '@nestjs/testing';
import { ThrottlerModule } from '@nestjs/throttler';
import * as http from 'http';
import { AppThrottlerGuard, AuthRateLimit, rateLimitOptions } from './rate-limit';

@Controller()
class DemoController {
  @Get('menu') menu() {
    return 'ok';
  }

  @AuthRateLimit()
  @Post('login')
  login() {
    return 'ok';
  }
}

async function hit(app: INestApplication, method: string, path: string): Promise<number> {
  const port = (app.getHttpServer().address() as { port: number }).port;
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, method, path }, (res) => {
      res.resume();
      resolve(res.statusCode ?? 0);
    });
    req.on('error', reject);
    req.end();
  });
}

describe('rate limits', () => {
  let app: INestApplication;

  beforeAll(async () => {
    const mod = await Test.createTestingModule({
      imports: [ThrottlerModule.forRoot(rateLimitOptions({ RATE_LIMIT_PER_MIN: '8', AUTH_RATE_LIMIT_PER_MIN: '3' }))],
      controllers: [DemoController],
      providers: [{ provide: APP_GUARD, useClass: AppThrottlerGuard }],
    }).compile();
    app = mod.createNestApplication();
    await app.listen(0, '127.0.0.1');
  });

  afterAll(async () => {
    await app.close();
  });

  it('limits a sign-in route at the auth limit, and other routes only at the general limit', async () => {
    const logins: number[] = [];
    for (let i = 0; i < 4; i++) logins.push(await hit(app, 'POST', '/login'));
    expect(logins).toEqual([201, 201, 201, 429]);

    // Counters are per route and address: the menu has its own general budget of 8.
    const menus: number[] = [];
    for (let i = 0; i < 9; i++) menus.push(await hit(app, 'GET', '/menu'));
    expect(menus.slice(0, 8).every((c) => c === 200)).toBe(true);
    expect(menus[8]).toBe(429);
  });

  it('reads limits from the environment with safe defaults', () => {
    const names = (o: any) => o.throttlers.map((t: any) => `${t.name}:${t.limit}`);
    expect(names(rateLimitOptions({}))).toEqual(['default:3000', 'auth:30']);
    expect(names(rateLimitOptions({ RATE_LIMIT_PER_MIN: 'abc', AUTH_RATE_LIMIT_PER_MIN: '-1' }))).toEqual(['default:3000', 'auth:30']);
  });
});
