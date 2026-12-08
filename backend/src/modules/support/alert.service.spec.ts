import { AlertService } from './alert.service';

function setup(responses: ({ ok: boolean; status: number } | Error)[]) {
  const created: any[] = [];
  const repo: any = {
    create: jest.fn(async (d: any) => {
      created.push(d);
      return { id: 'a1', ...d };
    }),
    markSent: jest.fn(async () => undefined),
  };
  const svc = new AlertService(repo);
  svc.sleep = jest.fn(async () => undefined);
  const queue = [...responses];
  svc.post = jest.fn(async () => {
    const r = queue.shift() ?? { ok: true, status: 200 };
    if (r instanceof Error) throw r;
    return r;
  });
  return { svc, repo, created };
}

describe('AlertService', () => {
  const saved = process.env.ALERT_WEBHOOK_URL;
  afterEach(() => {
    if (saved === undefined) delete process.env.ALERT_WEBHOOK_URL;
    else process.env.ALERT_WEBHOOK_URL = saved;
  });

  it('stores the alert and posts { text } to the webhook', async () => {
    process.env.ALERT_WEBHOOK_URL = 'https://hooks.example/x';
    const s = setup([{ ok: true, status: 200 }]);
    await s.svc.raise({ tenantId: 't1', kind: 'INCIDENT', severity: 'P1', title: 'High error rate', detail: 'caller 9876543210' });
    expect(s.created[0]).toMatchObject({ tenantId: 't1', kind: 'INCIDENT', severity: 'P1' });
    const [url, body] = (s.svc.post as jest.Mock).mock.calls[0] as unknown as [string, string];
    expect(url).toBe('https://hooks.example/x');
    expect(JSON.parse(body).text).toContain('[P1] High error rate');
    expect(JSON.parse(body).text).not.toContain('9876543210');
    expect(s.repo.markSent).toHaveBeenCalled();
  });

  it('retries three times, then gives up without throwing and leaves sentAt empty', async () => {
    process.env.ALERT_WEBHOOK_URL = 'https://hooks.example/x';
    const s = setup([{ ok: false, status: 500 }, new Error('timeout'), { ok: false, status: 502 }]);
    await expect(s.svc.raise({ kind: 'CHECK_FAILED', severity: 'P2', title: 't' })).resolves.toBeUndefined();
    expect(s.svc.post).toHaveBeenCalledTimes(3);
    expect(s.repo.markSent).not.toHaveBeenCalled();
  });

  it('succeeds on the second attempt', async () => {
    process.env.ALERT_WEBHOOK_URL = 'https://hooks.example/x';
    const s = setup([{ ok: false, status: 503 }, { ok: true, status: 200 }]);
    await s.svc.raise({ kind: 'CHECK_FAILED', severity: 'P2', title: 't' });
    expect(s.svc.post).toHaveBeenCalledTimes(2);
    expect(s.repo.markSent).toHaveBeenCalledTimes(1);
  });

  it('only stores the alert when no webhook is set, and never throws when storing fails', async () => {
    delete process.env.ALERT_WEBHOOK_URL;
    const s = setup([]);
    await s.svc.raise({ kind: 'DUNNING', severity: 'P3', title: 't' });
    expect(s.svc.post).not.toHaveBeenCalled();
    s.repo.create.mockRejectedValueOnce(new Error('db'));
    await expect(s.svc.raise({ kind: 'DUNNING', severity: 'P3', title: 't' })).resolves.toBeUndefined();
  });
});
