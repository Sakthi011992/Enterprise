import { renderQueueToken } from '../printing/print-renderer';
import { QueueHooks } from './queue-hooks';
import { QueueRateLimiter } from './queue-rate-limiter';
import { computeFlow, maskPhone, quoteFor, toEntryView, waitedMinutes } from './queue-view';
import { codeOf, entry, NOW } from './queue-test-kit';

const min = (m: number) => new Date(NOW.getTime() - m * 60_000);

describe('maskPhone', () => {
  it('keeps the first 2 and last 2 digits of the national number', () => {
    expect(maskPhone('+919876543210')).toBe('98••••••10');
    expect(maskPhone('+14155552671')).toBe('41••••••71');
  });
  it('handles null and very short numbers', () => {
    expect(maskPhone(null)).toBeNull();
    expect(maskPhone('')).toBeNull();
    expect(maskPhone('+1234')).toBe('••••');
  });
});

describe('waitedMinutes', () => {
  it('floors the minutes while open', () => {
    expect(waitedMinutes(entry({ createdAt: new Date(NOW.getTime() - 119_000) }), NOW)).toBe(1);
    expect(waitedMinutes(entry({ createdAt: NOW }), NOW)).toBe(0);
  });
  it('stops at closedAt, or seatedAt, once closed', () => {
    expect(waitedMinutes(entry({ status: 'NO_SHOW', createdAt: min(50), closedAt: min(20) }), NOW)).toBe(30);
    expect(waitedMinutes(entry({ status: 'SEATED', createdAt: min(50), closedAt: null, seatedAt: min(25) }), NOW)).toBe(25);
  });
  it('is never negative', () => {
    expect(waitedMinutes(entry({ createdAt: new Date(NOW.getTime() + 60_000) }), NOW)).toBe(0);
  });
});

describe('computeFlow', () => {
  const opts = { now: NOW, defaultMinutesPerParty: 8, seatings: [] as { partySize: number; seatedAt: Date }[] };

  it('ranks by createdAt inside each group; closed entries get nothing', () => {
    const flow = computeFlow(
      [
        entry({ id: 'b', partySize: 2, createdAt: min(10) }),
        entry({ id: 'a', partySize: 1, createdAt: min(20) }),
        entry({ id: 'x', partySize: 4, createdAt: min(15) }),
        entry({ id: 'gone', partySize: 2, status: 'CANCELLED', createdAt: min(30) }),
      ],
      opts,
    );
    expect(flow.get('a')).toEqual({ position: 1, etaMinutes: 10 });
    expect(flow.get('b')).toEqual({ position: 2, etaMinutes: 20 });
    expect(flow.get('x')).toEqual({ position: 1, etaMinutes: 10 });
    expect(flow.has('gone')).toBe(false);
  });

  it('ignores seatings older than 2 hours and of other groups', () => {
    const flow = computeFlow([entry({ id: 'a', partySize: 2 })], {
      ...opts,
      seatings: [
        { partySize: 2, seatedAt: min(200) },
        { partySize: 2, seatedAt: min(190) },
        { partySize: 2, seatedAt: min(180) },
        { partySize: 6, seatedAt: min(30) },
        { partySize: 6, seatedAt: min(20) },
        { partySize: 6, seatedAt: min(10) },
      ],
    });
    expect(flow.get('a')!.etaMinutes).toBe(10); // falls back to 8 min per party
  });
});

describe('quoteFor', () => {
  it('counts the active entries of the same group', () => {
    const active = [entry({ partySize: 2 }), entry({ partySize: 6 }), entry({ partySize: 1, status: 'CALLED' }), entry({ partySize: 2, status: 'SEATED' })];
    expect(quoteFor(2, active, { now: NOW, defaultMinutesPerParty: 8, seatings: [] })).toEqual({ position: 3, etaMinutes: 25 });
    expect(quoteFor(5, active, { now: NOW, defaultMinutesPerParty: 8, seatings: [] })).toEqual({ position: 2, etaMinutes: 20 });
  });
});

describe('toEntryView', () => {
  it('shows graceOver only for a CALLED party past its grace', () => {
    const called = entry({ status: 'CALLED', graceUntil: min(1) });
    expect(toEntryView(called, NOW).graceOver).toBe(true);
    expect(toEntryView({ ...called, graceUntil: new Date(NOW.getTime() + 60_000) }, NOW).graceOver).toBe(false);
    expect(toEntryView({ ...called, status: 'SEATED' }, NOW).graceOver).toBe(false);
  });

  it('gives area null for Any and never the raw phone', () => {
    const v = toEntryView(entry({ areaId: null }), NOW);
    expect(v.area).toBeNull();
    expect(v.phoneMasked).toBe('98••••••10');
    expect(JSON.stringify(v)).not.toContain('9876543210');
    expect(v.group).toBe('A');
  });
});

describe('QueueRateLimiter', () => {
  it('allows 10 joins a minute per IP and answers 429 RATE_LIMITED with retryAfter', async () => {
    const l = new QueueRateLimiter();
    let t = 1_000_000;
    l.now = () => t;
    for (let i = 0; i < 10; i++) l.consume('joinPerIp', '1.2.3.4');
    const err = await codeOf((async () => l.consume('joinPerIp', '1.2.3.4'))());
    expect(err).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    expect(err.details).toEqual({ retryAfter: 60 });
    l.consume('joinPerIp', '5.6.7.8'); // another IP is fine
    t += 60_001;
    l.consume('joinPerIp', '1.2.3.4'); // the window passed
  });

  it('allows 3 joins an hour per phone, and keeps counting across minutes', async () => {
    const l = new QueueRateLimiter();
    let t = 1_000_000;
    l.now = () => t;
    for (let i = 0; i < 3; i++) {
      l.consume('joinPerPhone', 'h');
      t += 20 * 60_000;
    }
    // 60 minutes after the first hit it has aged out, so one more is allowed, then the limit applies again
    l.consume('joinPerPhone', 'h');
    await expect((async () => l.consume('joinPerPhone', 'h'))()).rejects.toBeDefined();
  });

  it('sweeps idle keys without breaking the limits', () => {
    const l = new QueueRateLimiter();
    let t = 1_000_000;
    l.now = () => t;
    for (let i = 0; i < 500; i++) {
      t += 1;
      l.consume('readPerIp', `ip${i}`);
    }
    t += 61_000;
    for (let i = 0; i < 500; i++) l.consume('readPerIp', `again${i}`);
    expect((l as any).hits.size).toBeLessThan(1000);
  });
});

describe('QueueHooks', () => {
  it('does nothing until bound, and ignores a missing table id', () => {
    const h = new QueueHooks();
    expect(() => h.tableFreed('t1')).not.toThrow();
    const fn = jest.fn(async () => undefined);
    h.bind(fn);
    h.tableFreed(null);
    h.tableFreed(undefined);
    expect(fn).not.toHaveBeenCalled();
    h.tableFreed('t1');
    expect(fn).toHaveBeenCalledWith('t1');
  });

  it('never throws into the caller when the handler fails', async () => {
    const h = new QueueHooks();
    h.bind(async () => {
      throw new Error('boom');
    });
    expect(() => h.tableFreed('t1')).not.toThrow();
    await new Promise((r) => setImmediate(r));
  });
});

describe('renderQueueToken (paper token)', () => {
  const data = { outletName: 'Pegs & Bottles', token: 'W-001', guestName: 'Priya Menon', partySize: 2, areaName: 'Rooftop', position: 1, etaMinutes: 10, printedAt: '30 Nov 2026, 21:00' };

  it('has outlet, token, name, party, position, ETA and time', () => {
    const p = renderQueueToken(data, 80);
    const text = p.lines.map((l) => l.text).join('\n');
    expect(text).toContain('Pegs & Bottles');
    expect(text).toContain('W-001');
    expect(text).toContain('Name: Priya Menon');
    expect(text).toContain('Party of 2');
    expect(text).toContain('Seating: Rooftop');
    expect(text).toContain('Position: 1');
    expect(text).toContain('Wait: about 10 min');
    expect(text).toContain('30 Nov 2026, 21:00');
    expect(p.cut).toBe(true);
    expect(p.lines.find((l) => l.text === 'W-001')).toMatchObject({ bold: true, size: 2 });
  });

  it('says Any for no area and drops position and ETA for a closed entry; wraps to 32 columns on 58 mm', () => {
    const p = renderQueueToken({ ...data, areaName: null, position: null, etaMinutes: null, guestName: 'A very long guest name that needs to wrap' }, 58);
    const text = p.lines.map((l) => l.text).join('\n');
    expect(text).toContain('Seating: Any');
    expect(text).not.toContain('Position');
    expect(text).not.toContain('Wait:');
    expect(Math.max(...p.lines.map((l) => l.text.length))).toBeLessThanOrEqual(32);
  });
});
