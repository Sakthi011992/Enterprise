import { HttpException } from '@nestjs/common';
import { ANTHROPIC_URL, AnthropicProvider, FetchLike } from './provider/anthropic.provider';
import { selectAiProvider, UnconfiguredAiProvider } from './provider/ai-provider.factory';
import { MockAiProvider, parseDays, parsePriceRule, parseWindow } from './provider/mock.provider';
import { headerSignature, suggestMapping } from './mapping-rules';

const okResponse = (body: unknown, status = 200) => ({ status, ok: status < 300, text: async () => JSON.stringify(body) });

describe('Mock provider', () => {
  it('parses the happy hour sentence into a propose_price_rule call', async () => {
    const res = await new MockAiProvider().complete({
      system: '',
      messages: [{ role: 'user', content: 'Happy hour Mon–Thu 5–8 pm 30 % off beer' }],
      maxTokens: 100,
    });
    expect(res.toolCalls).toHaveLength(1);
    expect(res.toolCalls[0].name).toBe('propose_price_rule');
    expect(res.toolCalls[0].input).toMatchObject({ name: 'Happy hour', percentOff: 30, categoryNames: ['beer'], days: [1, 2, 3, 4], startTime: '17:00', endTime: '20:00' });
    expect(res.usage).toEqual({ input: 1, output: 1 });
  });

  it('parses days and windows', () => {
    expect(parseDays('Fri-Mon')).toEqual([5, 6, 0, 1]);
    expect(parseDays('Mon, Wed and Fri')).toEqual([1, 3, 5]);
    expect(parseDays('daily')).toHaveLength(7);
    expect(parseWindow('5pm to 8pm')).toEqual({ startTime: '17:00', endTime: '20:00' });
    expect(parseWindow('17:30-20:00')).toEqual({ startTime: '17:30', endTime: '20:00' });
    expect(parsePriceRule('hello there')).toBeNull();
  });

  it('maps headers by synonyms with confidence', async () => {
    const res = await new MockAiProvider().complete({
      system: '',
      purpose: 'mapping',
      messages: [{ role: 'user', content: JSON.stringify({ kind: 'MENU', headers: ['Item Name', 'Btl Rate', '30ml', '60ml', 'Rate', 'Veg/Non-Veg', 'Tax', 'Category', 'Zzz'] }) }],
      maxTokens: 100,
    });
    const cols = (res.toolCalls[0].input.columns as { header: string; target: string | null; confidence: string }[]);
    const by = Object.fromEntries(cols.map((c) => [c.header, c]));
    expect(by['Item Name']).toMatchObject({ target: 'item_name', confidence: 'HIGH' });
    expect(by['Btl Rate']).toMatchObject({ target: 'variant_price:bottle', confidence: 'CHECK' });
    expect(by['30ml'].target).toBe('variant_price:30 ml');
    expect(by['60ml'].target).toBe('variant_price:60 ml');
    expect(by['Rate'].target).toBe('price');
    expect(by['Veg/Non-Veg'].target).toBe('food_type');
    expect(by['Tax'].target).toBe('tax_class');
    expect(by['Category'].target).toBe('category');
    expect(by['Zzz']).toMatchObject({ target: null, confidence: 'LOW' });
  });

  it('answers with a template otherwise', async () => {
    const res = await new MockAiProvider().complete({ system: '', messages: [{ role: 'user', content: 'hi' }], maxTokens: 10 });
    expect(res.toolCalls).toEqual([]);
    expect(res.content.length).toBeGreaterThan(10);
  });

  it('header signature is sorted, lower-cased and trimmed', () => {
    expect(headerSignature([' Rate', 'item name '])).toBe('item name|rate');
    expect(suggestMapping('MENU', ['Rate', 'Price'])[1].target).toBeNull();
  });
});

describe('Anthropic provider', () => {
  it('sends the documented request and parses text, tool calls and usage', async () => {
    const calls: { url: string; init: Parameters<FetchLike>[1] }[] = [];
    const fetchFn: FetchLike = async (url, init) => {
      calls.push({ url, init });
      return okResponse({
        content: [
          { type: 'text', text: 'Here you go' },
          { type: 'tool_use', id: 't1', name: 'propose_vendors', input: { fileId: 'f' } },
        ],
        usage: { input_tokens: 2500, output_tokens: 40 },
      });
    };
    const p = new AnthropicProvider({ apiKey: 'sk-test', fetchFn });
    const res = await p.complete({
      system: 'sys',
      messages: [{ role: 'user', content: [{ type: 'text', text: 'hi' }, { type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: 'QQ==' } }] }],
      tools: [{ name: 'propose_vendors', description: 'd', input_schema: { type: 'object' } }],
      toolChoice: 'propose_vendors',
      maxTokens: 512,
    });
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toBe(ANTHROPIC_URL);
    expect(calls[0].init.method).toBe('POST');
    expect(calls[0].init.headers).toEqual({ 'x-api-key': 'sk-test', 'anthropic-version': '2023-06-01', 'content-type': 'application/json' });
    const body = JSON.parse(calls[0].init.body as string);
    expect(body).toMatchObject({
      model: 'claude-sonnet-5-5',
      max_tokens: 512,
      system: 'sys',
      tools: [{ name: 'propose_vendors', description: 'd', input_schema: { type: 'object' } }],
      tool_choice: { type: 'tool', name: 'propose_vendors' },
    });
    expect(body.messages[0].content[1]).toEqual({ type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: 'QQ==' } });
    expect(res).toEqual({ content: 'Here you go', toolCalls: [{ id: 't1', name: 'propose_vendors', input: { fileId: 'f' } }], usage: { input: 2500, output: 40 } });
  });

  it('works through the global fetch and honours AI_MODEL', async () => {
    const original = global.fetch;
    const spy = jest.fn(async () => okResponse({ content: [{ type: 'text', text: 'ok' }], usage: { input_tokens: 1, output_tokens: 1 } }));
    (global as unknown as { fetch: unknown }).fetch = spy;
    try {
      const p = selectAiProvider({ ANTHROPIC_API_KEY: 'k', AI_MODEL: 'claude-x' });
      expect(p.kind).toBe('anthropic');
      await p.complete({ system: 's', messages: [{ role: 'user', content: 'x' }], maxTokens: 5 });
      expect(spy).toHaveBeenCalledTimes(1);
      const [, init] = spy.mock.calls[0] as unknown as [string, { body: string }];
      expect(JSON.parse(init.body).model).toBe('claude-x');
    } finally {
      global.fetch = original;
    }
  });

  it('retries once on 429 and 5xx, then fails with 502', async () => {
    let n = 0;
    const flaky: FetchLike = async () => (++n === 1 ? okResponse({}, 429) : okResponse({ content: [{ type: 'text', text: 'ok' }], usage: { input_tokens: 1, output_tokens: 1 } }));
    const p = new AnthropicProvider({ apiKey: 'k', fetchFn: flaky, retryDelayMs: 0 });
    expect((await p.complete({ system: '', messages: [], maxTokens: 1 })).content).toBe('ok');
    expect(n).toBe(2);

    let m = 0;
    const down: FetchLike = async () => (m++, okResponse({}, 503));
    const q = new AnthropicProvider({ apiKey: 'k', fetchFn: down, retryDelayMs: 0 });
    await expect(q.complete({ system: '', messages: [], maxTokens: 1 })).rejects.toBeInstanceOf(HttpException);
    expect(m).toBe(2);
  });

  it('does not retry a 400', async () => {
    let n = 0;
    const bad: FetchLike = async () => (n++, okResponse({}, 400));
    const p = new AnthropicProvider({ apiKey: 'k', fetchFn: bad, retryDelayMs: 0 });
    await expect(p.complete({ system: '', messages: [], maxTokens: 1 })).rejects.toBeInstanceOf(HttpException);
    expect(n).toBe(1);
  });

  it('aborts after the timeout', async () => {
    const hang: FetchLike = (_u, init) =>
      new Promise((_res, rej) => init.signal?.addEventListener('abort', () => rej(Object.assign(new Error('aborted'), { name: 'AbortError' }))));
    const p = new AnthropicProvider({ apiKey: 'k', fetchFn: hang, timeoutMs: 10 });
    await expect(p.complete({ system: '', messages: [], maxTokens: 1 })).rejects.toMatchObject({ status: 504 });
  });
});

const REQ = { system: '', messages: [], maxTokens: 1 };

describe('provider selection', () => {
  it('chooses by env', async () => {
    expect(selectAiProvider({}).kind).toBe('mock');
    expect(selectAiProvider({ AI_PROVIDER: 'mock', ANTHROPIC_API_KEY: 'k' }).kind).toBe('mock');
    expect(selectAiProvider({ ANTHROPIC_API_KEY: 'k' }).kind).toBe('anthropic');
    const none = selectAiProvider({ AI_PROVIDER: 'anthropic' });
    expect(none).toBeInstanceOf(UnconfiguredAiProvider);
    await expect(none.complete(REQ)).rejects.toMatchObject({ status: 503 });
    try {
      await none.complete(REQ);
    } catch (e) {
      expect((e as HttpException).getResponse()).toMatchObject({ code: 'AI_NOT_CONFIGURED' });
    }
  });
});
