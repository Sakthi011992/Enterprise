jest.mock('../queue/queue.service', () => ({ QueueService: class {} }), { virtual: true });
import { BACKOFF_MS, QueueSenderService, STUCK_AFTER_MS } from './queue-sender.service';
import { PermanentSendError } from './providers/message-provider';
import { DEFAULT_QUEUE_CONFIG } from '../queue-config/queue-config.types';

const now = new Date('2026-11-30T15:00:00Z');
const row = (over: any = {}): any => ({
  id: 'm1',
  tenantId: 't1',
  entryId: 'e1',
  direction: 'OUT',
  channel: 'WHATSAPP',
  kind: 'TOKEN_CREATED',
  toE164: '+919876543210',
  body: 'hello',
  locale: 'en',
  status: 'QUEUED',
  attempts: 0,
  ...over,
});
const entry: any = { id: 'e1', tenantId: 't1', outletId: 'o1', token: 'W-001', guestName: 'Priya', quotedMinutes: 10, publicToken: 'p' };

function setup(rows: any[], opts: { claim?: boolean; smsFallback?: boolean } = {}) {
  const repo: any = {
    releaseStuck: jest.fn(async () => 0),
    dueQueued: jest.fn(async () => rows),
    claim: jest.fn(async () => opts.claim ?? true),
    markSent: jest.fn(async () => undefined),
    markRetry: jest.fn(async () => undefined),
    markFailed: jest.fn(async () => undefined),
    findEntry: jest.fn(async () => entry),
    outletName: jest.fn(async () => 'P&B'),
    createMessage: jest.fn(async () => ({})),
  };
  const config: any = { get: jest.fn(async () => ({ ...DEFAULT_QUEUE_CONFIG, smsFallback: { enabled: !!opts.smsFallback } })) };
  const wa: any = { channel: 'WHATSAPP', send: jest.fn(async () => ({ providerId: 'wamid.1' })) };
  const sms: any = { channel: 'SMS', send: jest.fn(async () => ({ providerId: 'sms.1' })) };
  const queue: any = { statusOf: jest.fn(async () => ({ token: 'W-001', position: 2, etaMinutes: 15, status: 'WAITING' })) };
  return { svc: new QueueSenderService(repo, config, wa, sms, queue), repo, wa, sms, queue };
}

describe('QueueSenderService', () => {
  it('claims, sends and records the provider id', async () => {
    const s = setup([row()]);
    expect(await s.svc.runOnce(now)).toBe(1);
    expect(s.repo.claim).toHaveBeenCalledWith('m1');
    expect(s.wa.send).toHaveBeenCalledWith('+919876543210', 'hello', {
      kind: 'TOKEN_CREATED',
      locale: 'en',
      vars: expect.objectContaining({ token: 'W-001', position: '2', eta: '15', outlet: 'P&B' }),
    });
    expect(s.repo.markSent).toHaveBeenCalledWith('m1', 'wamid.1');
  });

  it('does not send a row another worker already claimed', async () => {
    const s = setup([row()], { claim: false });
    expect(await s.svc.runOnce(now)).toBe(0);
    expect(s.wa.send).not.toHaveBeenCalled();
  });

  it('sends SMS rows through the SMS provider', async () => {
    const s = setup([row({ channel: 'SMS' })]);
    await s.svc.runOnce(now);
    expect(s.sms.send).toHaveBeenCalled();
    expect(s.wa.send).not.toHaveBeenCalled();
  });

  it('backs off 30 s then 2 min, and the third failure is FAILED', async () => {
    const s1 = setup([row({ attempts: 0 })]);
    s1.wa.send.mockRejectedValue(new Error('boom'));
    await s1.svc.runOnce(now);
    expect(s1.repo.markRetry).toHaveBeenCalledWith('m1', new Date(now.getTime() + BACKOFF_MS[0]), 'boom');

    const s2 = setup([row({ attempts: 1 })]);
    s2.wa.send.mockRejectedValue(new Error('boom'));
    await s2.svc.runOnce(now);
    expect(s2.repo.markRetry).toHaveBeenCalledWith('m1', new Date(now.getTime() + BACKOFF_MS[1]), 'boom');

    const s3 = setup([row({ attempts: 2 })]);
    s3.wa.send.mockRejectedValue(new Error('boom'));
    await s3.svc.runOnce(now);
    expect(s3.repo.markFailed).toHaveBeenCalledWith('m1', 'boom');
    expect(s3.repo.markRetry).not.toHaveBeenCalled();
  });

  it('enqueues an SMS copy after the final WhatsApp failure when the fallback is on', async () => {
    const s = setup([row({ attempts: 2 })], { smsFallback: true });
    s.wa.send.mockRejectedValue(new Error('boom'));
    await s.svc.runOnce(now);
    expect(s.repo.createMessage).toHaveBeenCalledWith(undefined, expect.objectContaining({ channel: 'SMS', kind: 'TOKEN_CREATED', toE164: '+919876543210', body: 'hello' }));
  });

  it('does not fall back when disabled, and never falls back from SMS', async () => {
    const a = setup([row({ attempts: 2 })]);
    a.wa.send.mockRejectedValue(new Error('boom'));
    await a.svc.runOnce(now);
    expect(a.repo.createMessage).not.toHaveBeenCalled();
    const b = setup([row({ attempts: 2, channel: 'SMS' })], { smsFallback: true });
    b.sms.send.mockRejectedValue(new Error('boom'));
    await b.svc.runOnce(now);
    expect(b.repo.createMessage).not.toHaveBeenCalled();
  });

  it('fails at once, without sending, when the phone was cleared', async () => {
    const s = setup([row({ toE164: null })]);
    await s.svc.runOnce(now);
    expect(s.wa.send).not.toHaveBeenCalled();
    expect(s.repo.markFailed).toHaveBeenCalled();
  });

  it('still sends with quoted values when statusOf fails', async () => {
    const s = setup([row()]);
    s.queue.statusOf.mockRejectedValue(new Error('nope'));
    await s.svc.runOnce(now);
    expect(s.wa.send.mock.calls[0][2].vars).toMatchObject({ position: '-', eta: '10' });
    expect(s.repo.markSent).toHaveBeenCalled();
  });

  describe('booking messages (Phase 6)', () => {
    const resRow: any = {
      id: 'res1', tenantId: 't1', outletId: 'o1', guestName: 'Arjun N', partySize: 6, startAt: new Date('2026-12-05T16:00:00Z'),
      publicToken: 'pubres', depositStatus: 'PAID', depositAmount: 1500,
    };
    const withReservation = (rows: any[], opts: any = {}) => {
      const s = setup(rows, opts);
      s.repo.findReservation = jest.fn(async () => resRow);
      s.repo.outletTimezone = jest.fn(async () => 'Asia/Kolkata');
      return s;
    };

    it('rebuilds the booking variables from the booking row at send time', async () => {
      const s = withReservation([row({ entryId: null, reservationId: 'res1', kind: 'RES_CONFIRMED' })]);
      await s.svc.runOnce(now);
      expect(s.repo.findEntry).not.toHaveBeenCalled();
      expect(s.repo.findReservation).toHaveBeenCalledWith('res1');
      expect(s.wa.send.mock.calls[0][2]).toEqual({
        kind: 'RES_CONFIRMED',
        locale: 'en',
        vars: expect.objectContaining({ name: 'Arjun N', party: '6', outlet: 'P&B', time: '21:30', deposit: '\u20B91,500', statusUrl: expect.stringContaining('/book/s/pubres') }),
      });
      expect(s.repo.markSent).toHaveBeenCalledWith('m1', 'wamid.1');
    });

    it('falls back to an SMS copy that keeps the reservationId after the last WhatsApp failure', async () => {
      const s = withReservation([row({ entryId: null, reservationId: 'res1', kind: 'RES_REMINDER', attempts: 2 })], { smsFallback: true });
      s.wa.send.mockRejectedValue(new Error('boom'));
      await s.svc.runOnce(now);
      expect(s.repo.createMessage).toHaveBeenCalledWith(undefined, expect.objectContaining({ channel: 'SMS', entryId: null, reservationId: 'res1', kind: 'RES_REMINDER' }));
    });

    it('a booking message whose booking vanished is still sent with the stored body (no vars)', async () => {
      const s = withReservation([row({ entryId: null, reservationId: 'gone', kind: 'RES_CANCELLED' })]);
      s.repo.findReservation = jest.fn(async () => null);
      await s.svc.runOnce(now);
      expect(s.wa.send).toHaveBeenCalledWith('+919876543210', 'hello', { kind: 'RES_CANCELLED', locale: 'en', vars: {} });
    });
  });

  it('is off under NODE_ENV=test', () => {
    const s = setup([]);
    s.svc.onModuleInit();
    expect((s.svc as any).timer).toBeUndefined();
  });

  it('re-queues rows that were claimed but never sent before taking new work', async () => {
    const s = setup([]);
    s.repo.releaseStuck.mockResolvedValueOnce(2);
    const now = new Date('2026-11-30T15:00:00Z');
    await s.svc.runOnce(now);
    expect(s.repo.releaseStuck).toHaveBeenCalledWith(new Date(now.getTime() - STUCK_AFTER_MS));
  });
});

// Phase 8 H-B
describe('QueueSenderService staff roster rows', () => {
  const staffRow = (over: any = {}) => row({ entryId: null, reservationId: null, kind: 'STAFF_ROSTER', body: 'Your week\nFri 20 Nov 19:00-02:00', ...over });

  it('sends the stored body as a session text with no entry or booking to rebuild variables from', async () => {
    const s = setup([staffRow()]);
    expect(await s.svc.runOnce(now)).toBe(1);
    expect(s.repo.findEntry).not.toHaveBeenCalled();
    expect(s.wa.send).toHaveBeenCalledWith('+919876543210', 'Your week\nFri 20 Nov 19:00-02:00', { kind: 'STAFF_ROSTER', locale: 'en', vars: {} });
    expect(s.repo.markSent).toHaveBeenCalledWith('m1', 'wamid.1');
  });

  it('gives up quietly after the final failure: no SMS copy for a row without an entry or booking', async () => {
    const s = setup([staffRow({ attempts: 2 })], { smsFallback: true });
    s.wa.send.mockRejectedValue(new Error('boom'));
    await s.svc.runOnce(now);
    expect(s.repo.markFailed).toHaveBeenCalled();
    expect(s.repo.createMessage).not.toHaveBeenCalled();
  });

  it('passes stored variables for a message with no entry or booking (a bill)', async () => {
    const vars = { outlet: 'P&B', number: 'INV-1', amount: '₹540.00', billUrl: 'u' };
    const s = setup([row({ entryId: null, reservationId: null, kind: 'BILL_SHARED', vars })]);
    await s.svc.runOnce(now);
    expect(s.wa.send).toHaveBeenCalledWith('+919876543210', 'hello', { kind: 'BILL_SHARED', locale: 'en', vars });
  });

  it('does not retry a permanent provider error', async () => {
    const s = setup([row()]);
    s.wa.send.mockRejectedValueOnce(new PermanentSendError('Meta HTTP 400 (code 131026)'));
    await s.svc.runOnce(now);
    expect(s.repo.markFailed).toHaveBeenCalledWith('m1', expect.stringContaining('131026'));
    expect(s.repo.markRetry).not.toHaveBeenCalled();
  });
});
