jest.mock('../queue/queue.service', () => ({ QueueService: class {} }), { virtual: true });
import { createHmac } from 'crypto';
import { WhatsAppWebhookController } from './whatsapp-webhook.controller';

const SECRET = 'appsecret';
const OLD = { ...process.env };
afterEach(() => {
  process.env = { ...OLD };
});

function setup() {
  const inbound: any = { handle: jest.fn(async () => ({ handled: 'STATUS', entryId: 'e1' })) };
  const repo: any = { advanceStatus: jest.fn(async () => undefined) };
  return { ctl: new WhatsAppWebhookController(inbound, repo), inbound, repo };
}
const post = (ctl: WhatsAppWebhookController, payload: any, signed: boolean | 'bad') => {
  const raw = Buffer.from(JSON.stringify(payload));
  const sig = signed === 'bad' ? 'sha256=' + '0'.repeat(64) : `sha256=${createHmac('sha256', SECRET).update(raw).digest('hex')}`;
  return ctl.receive({ rawBody: raw, body: payload } as any, signed ? sig : undefined);
};
const payload = {
  entry: [
    {
      changes: [
        {
          value: {
            statuses: [
              { id: 'w1', status: 'delivered' },
              { id: 'w2', status: 'read' },
              { id: 'w3', status: 'failed', errors: [{ title: 'Undeliverable' }] },
            ],
            messages: [{ from: '919876543210', type: 'text', text: { body: '5 MIN' } }, { from: '1', type: 'image' }],
          },
        },
      ],
    },
  ],
};

describe('WhatsAppWebhookController', () => {
  beforeEach(() => {
    process.env.WHATSAPP_APP_SECRET = SECRET;
    process.env.WHATSAPP_VERIFY_TOKEN = 'vt';
  });

  it('rejects missing and invalid signatures, and everything when no secret is configured', async () => {
    const { ctl, inbound } = setup();
    await expect(post(ctl, payload, false)).rejects.toMatchObject({ status: 401 });
    await expect(post(ctl, payload, 'bad')).rejects.toMatchObject({ status: 401 });
    delete process.env.WHATSAPP_APP_SECRET;
    await expect(post(ctl, payload, true)).rejects.toMatchObject({ status: 401 });
    expect(inbound.handle).not.toHaveBeenCalled();
  });

  it('applies status receipts and routes inbound text with a + prefix', async () => {
    const { ctl, inbound, repo } = setup();
    await expect(post(ctl, payload, true)).resolves.toEqual({ received: true });
    expect(repo.advanceStatus).toHaveBeenCalledWith('w1', 'DELIVERED');
    expect(repo.advanceStatus).toHaveBeenCalledWith('w2', 'READ');
    expect(repo.advanceStatus).toHaveBeenCalledWith('w3', 'FAILED', 'Undeliverable');
    expect(inbound.handle).toHaveBeenCalledTimes(1);
    expect(inbound.handle).toHaveBeenCalledWith('+919876543210', '5 MIN');
  });

  it('keeps going when one inbound message throws', async () => {
    const { ctl, inbound } = setup();
    inbound.handle.mockRejectedValueOnce(new Error('x'));
    await expect(post(ctl, payload, true)).resolves.toEqual({ received: true });
  });

  it('echoes the challenge only for a correct verify token', () => {
    const { ctl } = setup();
    const res: any = { status: jest.fn().mockReturnThis(), type: jest.fn().mockReturnThis(), send: jest.fn() };
    ctl.verify('subscribe', 'vt', '12345', res);
    expect(res.status).toHaveBeenCalledWith(200);
    expect(res.send).toHaveBeenCalledWith('12345');
    expect(() => ctl.verify('subscribe', 'wrong', '1', res)).toThrow();
    expect(() => ctl.verify('unsubscribe', 'vt', '1', res)).toThrow();
  });
});
