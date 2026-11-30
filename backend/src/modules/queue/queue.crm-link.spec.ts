import { CrmHooks } from '../crm/crm-hooks';
import { QueueHooks } from './queue-hooks';
import { QueueService } from './queue.service';
import { auth, cfg, FakeQueueRepo, NOW } from './queue-test-kit';

/** Phase 6 R-B: a queue entry with a stored phone links to (or creates) a customer profile. */

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

function setup(withCrm: boolean) {
  const repo = new FakeQueueRepo();
  const crm = new CrmHooks();
  const find = jest.fn(async () => ({ id: 'c1', created: true }));
  crm.bind({ findOrCreateByPhone: find } as any);
  const svc = new QueueService(
    repo as any,
    { get: jest.fn(async () => cfg()) } as any,
    { enqueue: jest.fn(async () => undefined) } as any,
    {} as any,
    {} as any,
    {} as any,
    { publish: jest.fn() } as any,
    new QueueHooks(),
    withCrm ? crm : undefined,
  );
  return { svc, find };
}

describe('QueueService.create: customer link', () => {
  it('calls findOrCreateByPhone with the queue source for a guest who shared a phone', async () => {
    const { svc, find } = setup(true);
    await svc.create({ guestName: 'Priya Menon', phone: '98765 43210', partySize: 2, whatsappConsent: true }, auth);
    expect(find).toHaveBeenCalledWith(expect.anything(), { tenantId: 't1', name: 'Priya Menon', phoneE164: '+919876543210', source: 'QUEUE' });
  });

  it('does nothing for a paper token (no consent, no stored phone)', async () => {
    const { svc, find } = setup(true);
    await svc.create({ guestName: 'Walk In', partySize: 2, whatsappConsent: false }, auth);
    expect(find).not.toHaveBeenCalled();
  });

  it('works without the CRM hook', async () => {
    const { svc } = setup(false);
    const v = await svc.create({ guestName: 'Priya Menon', phone: '9876543210', partySize: 2, whatsappConsent: true }, auth);
    expect(v.token).toBe('W-001');
  });
});
