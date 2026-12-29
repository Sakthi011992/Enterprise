import { LogMessageProvider } from './log.provider';
import { PermanentSendError } from './message-provider';
import { MetaWhatsAppProvider } from './meta.provider';

describe('LogMessageProvider', () => {
  beforeEach(() => jest.useFakeTimers());
  afterEach(() => jest.useRealTimers());

  it('logs the masked number only and fakes DELIVERED after 2 s and READ after 5 s', async () => {
    const sink = { advanceStatus: jest.fn(async () => undefined) };
    const p = new LogMessageProvider('WHATSAPP', sink);
    const lines: string[] = [];
    const spy = jest.spyOn((p as any).logger, 'log').mockImplementation((m: any) => void lines.push(String(m)));
    const { providerId } = await p.send('+919876543210', 'Hello', { kind: 'TOKEN_CREATED', locale: 'en', vars: {} });
    expect(providerId).toMatch(/^log-/);
    expect(lines.join('\n')).not.toContain('9876543210');
    expect(lines.join('\n')).toContain('+91********10');
    await jest.advanceTimersByTimeAsync(1999);
    expect(sink.advanceStatus).not.toHaveBeenCalled();
    await jest.advanceTimersByTimeAsync(1);
    expect(sink.advanceStatus).toHaveBeenCalledWith(providerId, 'DELIVERED');
    await jest.advanceTimersByTimeAsync(3000);
    expect(sink.advanceStatus).toHaveBeenLastCalledWith(providerId, 'READ');
    spy.mockRestore();
  });
});

describe('MetaWhatsAppProvider', () => {
  const env = {
    WHATSAPP_TOKEN: 'tok',
    WHATSAPP_PHONE_NUMBER_ID: '123',
    WHATSAPP_TPL_TOKEN_CREATED: 'queue_token',
    WHATSAPP_TPL_CALLED: 'queue_called',
    WHATSAPP_TPL_NO_SHOW: 'queue_noshow',
    WHATSAPP_TPL_RES_CONFIRMED: 'res_confirmed',
    WHATSAPP_TPL_RES_REMINDER: 'res_reminder',
    WHATSAPP_TPL_LANGS: 'en,hi',
  } as NodeJS.ProcessEnv;
  let fetchMock: jest.Mock;
  const realFetch = global.fetch;
  beforeEach(() => {
    fetchMock = jest.fn(async () => ({ ok: true, status: 200, text: async () => JSON.stringify({ messages: [{ id: 'wamid.1' }] }) }));
    (global as any).fetch = fetchMock;
  });
  afterAll(() => {
    global.fetch = realFetch;
  });

  it('sends TOKEN_CREATED as a template with ordered body parameters', async () => {
    const p = new MetaWhatsAppProvider(env);
    const r = await p.send('+919876543210', 'ignored', {
      kind: 'TOKEN_CREATED',
      locale: 'hi',
      vars: { name: 'Priya', token: 'W-001', position: '1', eta: '10', outlet: 'P&B' },
    });
    expect(r).toEqual({ providerId: 'wamid.1' });
    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toBe('https://graph.facebook.com/v25.0/123/messages');
    expect(init.method).toBe('POST');
    expect(init.headers.Authorization).toBe('Bearer tok');
    expect(JSON.parse(init.body)).toEqual({
      messaging_product: 'whatsapp',
      to: '919876543210',
      type: 'template',
      template: {
        name: 'queue_token',
        language: { code: 'hi' },
        components: [
          {
            type: 'body',
            parameters: ['Priya', 'W-001', '1', '10', 'P&B'].map((text) => ({ type: 'text', text })),
          },
        ],
      },
    });
  });

  it('uses the CALLED and NO_SHOW template names', async () => {
    const p = new MetaWhatsAppProvider(env);
    await p.send('+919876543210', 'x', { kind: 'CALLED', locale: 'en', vars: {} });
    await p.send('+919876543210', 'x', { kind: 'NO_SHOW', locale: 'en', vars: {} });
    expect(JSON.parse(fetchMock.mock.calls[0][1].body).template.name).toBe('queue_called');
    expect(JSON.parse(fetchMock.mock.calls[1][1].body).template.name).toBe('queue_noshow');
  });

  it('sends RES_CONFIRMED and RES_REMINDER as templates with the documented parameter order (Phase 6)', async () => {
    const p = new MetaWhatsAppProvider(env);
    const vars = { name: 'Arjun', party: '6', outlet: 'P&B', date: 'Sat, 5 Dec', time: '21:30', statusUrl: 'https://x/book/s/t' };
    await p.send('+919876543210', 'x', { kind: 'RES_CONFIRMED', locale: 'en', vars });
    await p.send('+919876543210', 'x', { kind: 'RES_REMINDER', locale: 'en', vars });
    const a = JSON.parse(fetchMock.mock.calls[0][1].body).template;
    const b = JSON.parse(fetchMock.mock.calls[1][1].body).template;
    expect(a.name).toBe('res_confirmed');
    expect(a.components[0].parameters.map((x: any) => x.text)).toEqual(['Arjun', '6', 'P&B', 'Sat, 5 Dec', '21:30', 'https://x/book/s/t']);
    expect(b.name).toBe('res_reminder');
    expect(b.components[0].parameters.map((x: any) => x.text)).toEqual(['6', 'P&B', '21:30']);
  });

  it('sends cancel, no-show and ack booking messages as session text', async () => {
    const p = new MetaWhatsAppProvider(env);
    for (const kind of ['RES_CANCELLED', 'RES_NO_SHOW', 'RES_CONFIRM_ACK'] as const) {
      await p.send('+919876543210', 'text', { kind, locale: 'en', vars: {} });
    }
    expect(fetchMock.mock.calls.map((c: any[]) => JSON.parse(c[1].body).type)).toEqual(['text', 'text', 'text']);
  });

  it('sends replies as session text', async () => {
    const p = new MetaWhatsAppProvider(env);
    await p.send('+919876543210', 'Reply STATUS', { kind: 'HELP', locale: 'en', vars: {} });
    expect(JSON.parse(fetchMock.mock.calls[0][1].body)).toEqual({
      messaging_product: 'whatsapp',
      to: '919876543210',
      type: 'text',
      text: { body: 'Reply STATUS', preview_url: true },
    });
  });

  it('throws on HTTP errors, a missing template name and missing credentials', async () => {
    fetchMock.mockResolvedValueOnce({ ok: false, status: 400, text: async () => '{"error":"bad"}' });
    await expect(new MetaWhatsAppProvider(env).send('+91', 'x', { kind: 'HELP', locale: 'en', vars: {} })).rejects.toThrow(/HTTP 400/);
    await expect(
      new MetaWhatsAppProvider({ ...env, WHATSAPP_TPL_CALLED: '' }).send('+91', 'x', { kind: 'CALLED', locale: 'en', vars: {} }),
    ).rejects.toThrow(/WHATSAPP_TPL_CALLED/);
    await expect(new MetaWhatsAppProvider({} as NodeJS.ProcessEnv).send('+91', 'x', { kind: 'HELP', locale: 'en', vars: {} })).rejects.toThrow(
      /not set/,
    );
  });

  const lastBody = () => JSON.parse(fetchMock.mock.calls[fetchMock.mock.calls.length - 1][1].body);

  it('sends BILL_SHARED as its template, and never as text when the template is missing', async () => {
    const vars = { outlet: 'P&B', number: 'INV-1', amount: '₹540.00', billUrl: 'https://x/#/bill/t' };
    await new MetaWhatsAppProvider({ ...env, WHATSAPP_TPL_BILL: 'bill_ready' }).send('+91', 'x', { kind: 'BILL_SHARED', locale: 'en', vars });
    expect(lastBody().template.name).toBe('bill_ready');
    expect(lastBody().template.components[0].parameters.map((x: any) => x.text)).toEqual(['P&B', 'INV-1', '₹540.00', 'https://x/#/bill/t']);
    await expect(new MetaWhatsAppProvider(env).send('+91', 'x', { kind: 'BILL_SHARED', locale: 'en', vars })).rejects.toThrow(/WHATSAPP_TPL_BILL is not set/);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('puts an OTP in the body and the copy button of the authentication template; text without one', async () => {
    const opts = { kind: 'ONLINE_OTP' as const, locale: 'en', vars: { outlet: 'P&B', code: '482913' } };
    await new MetaWhatsAppProvider({ ...env, WHATSAPP_TPL_ONLINE_OTP: 'otp' }).send('+91', 'x', opts);
    const code = [{ type: 'text', text: '482913' }];
    expect(lastBody().template.components).toEqual([
      { type: 'body', parameters: code },
      { type: 'button', sub_type: 'url', index: '0', parameters: code },
    ]);
    await new MetaWhatsAppProvider(env).send('+91', 'x', opts);
    expect(lastBody().type).toBe('text');
  });

  it('uses a cancel template when one is set', async () => {
    const vars = { outlet: 'P&B', date: 'Sat, 5 Dec', time: '21:30' };
    await new MetaWhatsAppProvider({ ...env, WHATSAPP_TPL_RES_CANCELLED: 'res_cancelled' }).send('+91', 'x', { kind: 'RES_CANCELLED', locale: 'en', vars });
    expect(lastBody().template.components[0].parameters.map((x: any) => x.text)).toEqual(['P&B', 'Sat, 5 Dec', '21:30']);
  });

  it('falls back to an approved language, and cleans values Meta would refuse', async () => {
    const p = new MetaWhatsAppProvider({ ...env, WHATSAPP_TPL_LANGS: undefined });
    await p.send('+91', 'x', { kind: 'NO_SHOW', locale: 'ta', vars: { token: 'W\n\t 1', outlet: ' ' } });
    expect(lastBody().template.language.code).toBe('en');
    expect(lastBody().template.components[0].parameters.map((x: any) => x.text)).toEqual(['W 1', '-']);
  });

  it('gives up at once on errors a retry cannot fix, and retries the rest', async () => {
    const p = new MetaWhatsAppProvider(env);
    const fail = async (status: number, body: string) => {
      fetchMock.mockResolvedValueOnce({ ok: false, status, text: async () => body });
      return p.send('+91', 'x', { kind: 'HELP', locale: 'en', vars: {} }).catch((e) => e);
    };
    const coded = (code: number) => JSON.stringify({ error: { code, message: 'm' } });
    for (const code of [190, 131026, 132001]) expect(await fail(400, coded(code))).toBeInstanceOf(PermanentSendError);
    for (const e of [await fail(400, coded(131056)), await fail(503, coded(190)), await fail(502, '<html>')]) {
      expect(e).toBeInstanceOf(Error);
      expect(e).not.toBeInstanceOf(PermanentSendError);
    }
  });

  it('lists what is still missing from the setup', () => {
    expect(new MetaWhatsAppProvider(env).missingConfig()).toEqual(expect.arrayContaining(['WHATSAPP_APP_SECRET', 'WHATSAPP_TPL_BILL']));
    expect(new MetaWhatsAppProvider(env).missingConfig()).not.toContain('WHATSAPP_TOKEN');
  });
});
