import { HttpException } from '@nestjs/common';
import { makeServices, FakeState } from './entitlements-test-kit';
import { usagePeriod } from './limit.service';

async function failure(p: Promise<unknown>): Promise<HttpException> {
  try {
    await p;
  } catch (e) {
    return e as HttpException;
  }
  throw new Error('expected a failure');
}
const body = (e: HttpException) => e.getResponse() as { code: string; details?: Record<string, unknown> };

describe('LimitService.assertCanAdd', () => {
  it('lets the add through under the limit', async () => {
    const { limits } = makeServices({ users: 14 }); // Growth: 15 users
    await expect(limits.assertCanAdd('t1', 'users')).resolves.toBeUndefined();
  });

  it('refuses the 16th user with 403 LIMIT_REACHED { key, limit, used }', async () => {
    const { limits } = makeServices({ users: 15 });
    const e = await failure(limits.assertCanAdd('t1', 'users'));
    expect(e.getStatus()).toBe(403);
    expect(body(e)).toMatchObject({ code: 'LIMIT_REACHED', details: { key: 'users', limit: 15, used: 15 } });
  });

  it('checks screens and outlets against their own counts and limits', async () => {
    const screens = makeServices({ screens: 5 }); // Growth: 5 screens
    expect(body(await failure(screens.limits.assertCanAdd('t1', 'screens'))).details).toEqual({ key: 'screens', limit: 5, used: 5 });
    const outlets = makeServices({ outlets: 1 }); // Growth: 1 outlet
    expect(body(await failure(outlets.limits.assertCanAdd('t1', 'outlets'))).details).toEqual({ key: 'outlets', limit: 1, used: 1 });
    const room = makeServices({ screens: 4, outlets: 0 });
    await expect(room.limits.assertCanAdd('t1', 'screens')).resolves.toBeUndefined();
    await expect(room.limits.assertCanAdd('t1', 'outlets')).resolves.toBeUndefined();
  });

  it('can check several at once (n)', async () => {
    const { limits } = makeServices({ users: 13 });
    await expect(limits.assertCanAdd('t1', 'users', 2)).resolves.toBeUndefined();
    expect(body(await failure(limits.assertCanAdd('t1', 'users', 3))).code).toBe('LIMIT_REACHED');
  });

  it('never refuses an unlimited plan', async () => {
    const { limits } = makeServices({ planKey: 'enterprise', users: 9999 });
    await expect(limits.assertCanAdd('t1', 'users')).resolves.toBeUndefined();
  });

  it('adds add-on deltas and honours limit overrides', async () => {
    const pack = makeServices({ screens: 5, addonKeys: [{ key: 'screen_pack', quantity: 1 }] }); // 5 + 5
    await expect(pack.limits.assertCanAdd('t1', 'screens')).resolves.toBeUndefined();
    const override = makeServices({ users: 15, limitOverrides: [{ key: 'users', value: 20 }] });
    await expect(override.limits.assertCanAdd('t1', 'users')).resolves.toBeUndefined();
    const lowered = makeServices({ users: 3, limitOverrides: [{ key: 'users', value: 3 }] });
    expect(body(await failure(lowered.limits.assertCanAdd('t1', 'users'))).details).toMatchObject({ limit: 3, used: 3 });
  });

  it('does not limit a tenant without a subscription row', async () => {
    const { limits } = makeServices({ noSubscription: true, users: 500 });
    await expect(limits.assertCanAdd('t1', 'users')).resolves.toBeUndefined();
  });

  it('ignores keys it does not count', async () => {
    const { limits } = makeServices({ users: 500 });
    await expect(limits.assertCanAdd('t1', 'storage_gb' as never)).resolves.toBeUndefined();
  });
});

describe('LimitService.meter', () => {
  const growth = (usage: FakeState['usage'] = {}) => makeServices({ usage });

  it('counts WhatsApp messages against the monthly limit (Growth: 5,000)', async () => {
    const { limits, state } = growth({ whatsapp_messages: 4998 });
    await limits.meter('t1', 'whatsapp_messages', 1);
    await limits.meter('t1', 'whatsapp_messages', 1);
    expect(state.usage.whatsapp_messages).toBe(5000);
  });

  it('refuses a WhatsApp message over the limit with 403 LIMIT_REACHED and does not count it', async () => {
    const { limits, state } = growth({ whatsapp_messages: 5000 });
    const e = await failure(limits.meter('t1', 'whatsapp_messages', 1));
    expect(e.getStatus()).toBe(403);
    expect(body(e)).toMatchObject({ code: 'LIMIT_REACHED', details: { key: 'whatsapp_messages', limit: 5000, used: 5000 } });
    expect(state.usage.whatsapp_messages).toBe(5000);
  });

  it('refuses AI credits over the allowance with 402 AI_CREDITS_EXHAUSTED', async () => {
    const { limits, state } = makeServices({ planKey: 'pro', usage: { ai_credits: 499 } }); // Pro: 500
    await limits.meter('t1', 'ai_credits', 1);
    const e = await failure(limits.meter('t1', 'ai_credits', 1));
    expect(e.getStatus()).toBe(402);
    expect(body(e)).toMatchObject({ code: 'AI_CREDITS_EXHAUSTED', details: { key: 'ai_credits', limit: 500, used: 500 } });
    expect(state.usage.ai_credits).toBe(500);
  });

  it('refuses a call that is bigger than what is left, without partial use', async () => {
    const { limits, state } = makeServices({ planKey: 'pro', usage: { ai_credits: 495 } });
    expect(body(await failure(limits.meter('t1', 'ai_credits', 10))).code).toBe('AI_CREDITS_EXHAUSTED');
    expect(state.usage.ai_credits).toBe(495);
  });

  it('refuses AI credits on a plan with none (Growth without the add-on) and allows them with it', async () => {
    const none = growth();
    expect(body(await failure(none.limits.meter('t1', 'ai_credits', 1))).code).toBe('AI_CREDITS_EXHAUSTED');
    const addon = makeServices({ addonKeys: [{ key: 'ai_assistant', quantity: 1 }] }); // +500
    await addon.limits.meter('t1', 'ai_credits', 3);
    expect(addon.state.usage.ai_credits).toBe(3);
  });

  it('counts but never refuses on an unlimited plan', async () => {
    const { limits, state } = makeServices({ planKey: 'enterprise' });
    await limits.meter('t1', 'ai_credits', 100000);
    expect(state.usage.ai_credits).toBe(100000);
  });

  it('ignores zero and negative amounts, and refund gives units back', async () => {
    const { limits, state } = growth({ whatsapp_messages: 10 });
    await limits.meter('t1', 'whatsapp_messages', 0);
    await limits.meter('t1', 'whatsapp_messages', -5);
    expect(state.usage.whatsapp_messages).toBe(10);
    await limits.refund('t1', 'whatsapp_messages', 4);
    expect(state.usage.whatsapp_messages).toBe(6);
    await limits.refund('t1', 'whatsapp_messages', 99);
    expect(state.usage.whatsapp_messages).toBe(0);
  });
});

describe('LimitService.remaining and usagePeriod', () => {
  it('returns what is left, and null when unlimited', async () => {
    const { limits } = makeServices({ users: 4, usage: { whatsapp_messages: 100 } });
    expect(await limits.remaining('t1', 'users')).toBe(11);
    expect(await limits.remaining('t1', 'whatsapp_messages')).toBe(4900);
    const ent = makeServices({ planKey: 'enterprise' });
    expect(await ent.limits.remaining('t1', 'users')).toBeNull();
    const over = makeServices({ users: 20 });
    expect(await over.limits.remaining('t1', 'users')).toBe(0);
  });

  it('keys the monthly meter by the IST calendar month', () => {
    expect(usagePeriod(new Date('2026-12-08T10:00:00Z'))).toBe('2026-12');
    expect(usagePeriod(new Date('2026-12-31T19:00:00Z'))).toBe('2027-01'); // 00:30 IST on 1 Jan
    expect(usagePeriod(new Date('2026-12-31T18:00:00Z'))).toBe('2026-12');
  });
});
