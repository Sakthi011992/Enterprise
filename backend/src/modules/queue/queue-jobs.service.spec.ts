import { QueueJobsService, QUEUE_PHONE_RETENTION_MS } from './queue-jobs.service';
import { QueueService } from './queue.service';
import { cfg, entry, FakeQueueRepo, NOW } from './queue-test-kit';

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

const min = (m: number) => new Date(NOW.getTime() - m * 60_000);

function setup(config = cfg()) {
  const repo = new FakeQueueRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const messaging: any = { enqueue: jest.fn(async () => undefined) };
  const realtime: any = { publish: jest.fn() };
  const queue = new QueueService(repo as any, configSvc, messaging, {} as any, {} as any, {} as any, realtime, {} as any);
  const notifications: any = { notify: jest.fn(async () => ['u1', 'u2']) };
  const jobs = new QueueJobsService(repo as any, configSvc, queue, notifications, realtime);
  return { jobs, repo, messaging, realtime, notifications };
}

describe('QueueJobsService: grace alert', () => {
  it('alerts the host once when the grace period is over', async () => {
    const { jobs, repo, notifications, realtime } = setup();
    repo.entries = [entry({ id: 'e', token: 'W-002', guestName: 'Rahul Sharma', status: 'CALLED', calledAt: min(11), graceUntil: min(1) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 1, noShows: 0 });
    expect(notifications.notify).toHaveBeenCalledWith(
      expect.objectContaining({ tenantId: 't1', outletId: 'o1', permissionKey: 'guests.queue', type: 'queue_grace', title: 'W-002 · grace over', data: { entryId: 'e' } }),
    );
    expect(repo.entries[0].graceAlertedAt).toEqual(NOW);
    const events = realtime.publish.mock.calls[0][0];
    expect(events.map((x: any) => [x.scope, x.event])).toEqual([['user', 'queue.grace'], ['user', 'queue.grace'], ['outlet', 'queue.updated']]);

    // The next run does not alert again.
    expect(await jobs.checkCalled(new Date(NOW.getTime() + 30_000))).toEqual({ alerted: 0, noShows: 0 });
    expect(notifications.notify).toHaveBeenCalledTimes(1);
  });

  it('does nothing while the party is still inside the grace period', async () => {
    const { jobs, repo, notifications } = setup();
    repo.entries = [entry({ status: 'CALLED', calledAt: min(2), graceUntil: new Date(NOW.getTime() + 8 * 60_000) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
    expect(notifications.notify).not.toHaveBeenCalled();
  });

  it('ignores parties that are not CALLED', async () => {
    const { jobs, repo, notifications } = setup();
    repo.entries = [entry({ status: 'WAITING' }), entry({ status: 'ON_HOLD' }), entry({ status: 'SEATED', graceUntil: min(5) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
    expect(notifications.notify).not.toHaveBeenCalled();
  });

  it('a "5 MIN" extension re-arms the alert for the new deadline', async () => {
    const { jobs, repo, notifications } = setup();
    repo.entries = [entry({ status: 'CALLED', calledAt: min(11), graceUntil: min(1), graceAlertedAt: min(0.5) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
    repo.entries[0].graceAlertedAt = null; // what extendGrace does
    repo.entries[0].graceUntil = new Date(NOW.getTime() + 5 * 60_000);
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
    expect(await jobs.checkCalled(new Date(NOW.getTime() + 6 * 60_000))).toEqual({ alerted: 1, noShows: 0 });
    expect(notifications.notify).toHaveBeenCalledTimes(1);
  });

  it('one failing entry does not stop the others', async () => {
    const { jobs, repo, notifications } = setup();
    repo.entries = [
      entry({ id: 'bad', token: 'W-001', status: 'CALLED', calledAt: min(11), graceUntil: min(1) }),
      entry({ id: 'ok', token: 'W-002', status: 'CALLED', calledAt: min(11), graceUntil: min(1) }),
    ];
    notifications.notify.mockRejectedValueOnce(new Error('db down'));
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 1, noShows: 0 });
    expect(notifications.notify).toHaveBeenCalledTimes(2);
  });
});

describe('QueueJobsService: auto no-show', () => {
  it('marks a party no-show after autoNoShowAfterMinutes and queues NO_SHOW', async () => {
    const { jobs, repo, messaging } = setup(); // 20 min
    repo.entries = [entry({ id: 'e', status: 'CALLED', calledAt: min(21), graceUntil: min(11) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 1 });
    expect(repo.entries[0]).toMatchObject({ status: 'NO_SHOW', closedAt: NOW, closedReason: 'no_show' });
    expect(messaging.enqueue.mock.calls.map((c: any[]) => c[2])).toEqual(['NO_SHOW']);
  });

  it('waits for the full period', async () => {
    const { jobs, repo } = setup();
    repo.entries = [entry({ status: 'CALLED', calledAt: min(19), graceUntil: min(9), graceAlertedAt: min(8) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
    expect(repo.entries[0].status).toBe('CALLED');
  });

  it('is off when autoNoShowAfterMinutes is 0 (the grace alert still fires)', async () => {
    const { jobs, repo } = setup(cfg({ autoNoShowAfterMinutes: 0 }));
    repo.entries = [entry({ status: 'CALLED', calledAt: min(300), graceUntil: min(290) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 1, noShows: 0 });
    expect(repo.entries[0].status).toBe('CALLED');
  });

  it('uses each outlet\'s own setting', async () => {
    const { jobs, repo } = setup(cfg({ autoNoShowAfterMinutes: 30, graceMinutes: 10 }));
    repo.entries = [entry({ status: 'CALLED', calledAt: min(25), graceUntil: min(15), graceAlertedAt: min(14) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
  });

  it('a call that was re-called restarts the clock', async () => {
    const { jobs, repo } = setup();
    repo.entries = [entry({ status: 'CALLED', callCount: 2, calledAt: min(1), graceUntil: new Date(NOW.getTime() + 9 * 60_000) })];
    expect(await jobs.checkCalled(NOW)).toEqual({ alerted: 0, noShows: 0 });
  });

  it('no WhatsApp for an entry without consent (paper token), but it is still marked', async () => {
    const { jobs, repo, messaging } = setup();
    repo.entries = [entry({ status: 'CALLED', calledAt: min(25), graceUntil: min(15), whatsappConsent: false, phoneE164: null })];
    await jobs.checkCalled(NOW);
    expect(repo.entries[0].status).toBe('NO_SHOW');
    expect(messaging.enqueue).not.toHaveBeenCalled();
  });
});

describe('QueueJobsService: phone retention', () => {
  it('blanks phones older than 90 days, once a day, from runJobs', async () => {
    const { jobs, repo } = setup();
    await jobs.runJobs(NOW);
    expect(repo.blanked).toEqual(new Date(NOW.getTime() - QUEUE_PHONE_RETENTION_MS));
    expect(QUEUE_PHONE_RETENTION_MS).toBe(90 * 24 * 60 * 60 * 1000);

    repo.blanked = null;
    await jobs.runJobs(new Date(NOW.getTime() + 60_000));
    expect(repo.blanked).toBeNull(); // not again within a day
    await jobs.runJobs(new Date(NOW.getTime() + 25 * 60 * 60 * 1000));
    expect(repo.blanked).not.toBeNull();
  });

  it('runJobs also runs the grace and no-show checks', async () => {
    const { jobs, repo } = setup();
    repo.entries = [entry({ status: 'CALLED', calledAt: min(25), graceUntil: min(15) })];
    await jobs.runJobs(NOW);
    expect(repo.entries[0].status).toBe('NO_SHOW');
  });

  it('does not start the timer when NODE_ENV=test', () => {
    const { jobs } = setup();
    jobs.onModuleInit();
    expect((jobs as any).timer).toBeUndefined();
    jobs.onModuleDestroy();
  });
});
