import { QueueMessagingService } from './queue-messaging.service';
import { DEFAULT_QUEUE_CONFIG } from '../queue-config/queue-config.types';
import { maskPhone, renderTemplate } from './queue-templates';

const entry = (over: any = {}): any => ({
  id: 'e1',
  tenantId: 't1',
  outletId: 'o1',
  token: 'W-001',
  guestName: 'Priya',
  phoneE164: '+919876543210',
  whatsappConsent: true,
  quotedMinutes: 10,
  publicToken: 'pub123',
  ...over,
});

function setup(cfg: any = DEFAULT_QUEUE_CONFIG) {
  const repo: any = { createMessage: jest.fn(async () => ({})), outletName: jest.fn(async () => 'Pegs & Bottles') };
  const config: any = { get: jest.fn(async () => cfg) };
  return { svc: new QueueMessagingService(repo, config), repo };
}
const tx: any = {};

describe('QueueMessagingService.enqueue', () => {
  it('writes a QUEUED WhatsApp row with the rendered body and the entry phone', async () => {
    const { svc, repo } = setup();
    await svc.enqueue(tx, entry(), 'TOKEN_CREATED', { position: '1', eta: '10' });
    expect(repo.createMessage).toHaveBeenCalledTimes(1);
    const [, data] = repo.createMessage.mock.calls[0];
    expect(data).toMatchObject({ tenantId: 't1', entryId: 'e1', channel: 'WHATSAPP', kind: 'TOKEN_CREATED', toE164: '+919876543210', locale: 'en' });
    expect(data.body).toContain('W-001');
    expect(data.body).toContain('Pegs & Bottles');
    expect(data.body).toContain('/q/s/pub123');
  });
  it('does nothing without phone, without consent, or when whatsapp is disabled', async () => {
    const a = setup();
    await a.svc.enqueue(tx, entry({ phoneE164: null }), 'CALLED', {});
    await a.svc.enqueue(tx, entry({ whatsappConsent: false }), 'CALLED', {});
    expect(a.repo.createMessage).not.toHaveBeenCalled();
    const b = setup({ ...DEFAULT_QUEUE_CONFIG, whatsapp: { enabled: false } });
    await b.svc.enqueue(tx, entry(), 'CALLED', {});
    expect(b.repo.createMessage).not.toHaveBeenCalled();
  });
  it('uses the config default locale', async () => {
    const { svc, repo } = setup({ ...DEFAULT_QUEUE_CONFIG, defaultLocale: 'ta' });
    await svc.enqueue(tx, entry(), 'HELP', {});
    expect(repo.createMessage.mock.calls[0][1].locale).toBe('ta');
  });
});

describe('QueueMessagingService.enqueueReservation (Phase 6)', () => {
  const res = (over: any = {}): any => ({
    id: 'r1', tenantId: 't1', outletId: 'o1', guestName: 'Arjun N', phoneE164: '+919800000030', whatsappConsent: true, partySize: 6,
    publicToken: 'pubres', ...over,
  });
  const vars = { date: 'Sat, 5 Dec', time: '21:30', deposit: '\u20B91,500' };

  it('writes a QUEUED WhatsApp row with reservationId, no entryId and the rendered booking text', async () => {
    const { svc, repo } = setup();
    await svc.enqueueReservation(tx, res(), 'RES_CONFIRMED', vars);
    const [, data] = repo.createMessage.mock.calls[0];
    expect(data).toMatchObject({ tenantId: 't1', entryId: null, reservationId: 'r1', channel: 'WHATSAPP', kind: 'RES_CONFIRMED', toE164: '+919800000030', locale: 'en' });
    expect(data.body).toContain('Arjun N');
    expect(data.body).toContain('Pegs & Bottles');
    expect(data.body).toContain('Sat, 5 Dec, 21:30');
    expect(data.body).toContain('for 6');
    expect(data.body).toMatch(/\/book\/s\/pubres/);
    expect(data.body).not.toContain('{');
  });

  it('does nothing without phone, without consent, or when WhatsApp is off for the outlet', async () => {
    const a = setup();
    await a.svc.enqueueReservation(tx, res({ phoneE164: null }), 'RES_REMINDER', vars);
    await a.svc.enqueueReservation(tx, res({ whatsappConsent: false }), 'RES_REMINDER', vars);
    expect(a.repo.createMessage).not.toHaveBeenCalled();
    const b = setup({ ...DEFAULT_QUEUE_CONFIG, whatsapp: { enabled: false } });
    await b.svc.enqueueReservation(tx, res(), 'RES_REMINDER', vars);
    expect(b.repo.createMessage).not.toHaveBeenCalled();
  });

  it('uses the outlet default locale and an explicit outlet variable when given', async () => {
    const { svc, repo } = setup({ ...DEFAULT_QUEUE_CONFIG, defaultLocale: 'ta' });
    await svc.enqueueReservation(tx, res(), 'RES_CANCELLED', { ...vars, outlet: 'Rooftop' });
    expect(repo.createMessage.mock.calls[0][1]).toMatchObject({ locale: 'ta' });
    expect(repo.createMessage.mock.calls[0][1].body).toContain('Rooftop');
    expect(repo.outletName).not.toHaveBeenCalled();
  });

  it('every booking kind has copy in en, ta and hi (ta and hi are English TODOs) with no unknown variables', () => {
    for (const kind of ['RES_CONFIRMED', 'RES_REMINDER', 'RES_CANCELLED', 'RES_NO_SHOW', 'RES_CONFIRM_ACK'] as const) {
      for (const loc of ['en', 'ta', 'hi']) {
        const text = renderTemplate(kind, loc, { name: 'A', date: 'd', time: 't', party: '2', outlet: 'o', deposit: '', statusUrl: 'u' });
        expect(text.length).toBeGreaterThan(10);
        expect(text).not.toContain('{');
      }
    }
    expect(renderTemplate('RES_REMINDER', 'en', {})).toMatch(/CONFIRM/);
  });
});

describe('templates', () => {
  it('renders variables and blanks unknown ones', () => {
    expect(renderTemplate('GRACE_REFUSED', 'en', { token: 'W-009' })).toContain('W-009');
    expect(renderTemplate('STATUS', 'en', {})).not.toContain('{');
  });
  it('masks phones', () => {
    expect(maskPhone('+919876543210')).toBe('+91********10');
    expect(maskPhone(null)).toBe('(none)');
  });
});

// Phase 8 H-B
describe('QueueMessagingService.enqueueStaff (Phase 8)', () => {
  const vars = { name: 'Meera', outlet: 'Pegs & Bottles', week: '16 Nov', shifts: 'Fri 20 Nov 19:00-02:00 Main bar' };

  it('writes a STAFF_ROSTER row with no entry and no reservation', async () => {
    const { svc, repo } = setup();
    const ok = await svc.enqueueStaff(tx, { tenantId: 't1', outletId: 'o1', toE164: '+919876500201', vars });
    expect(ok).toBe(true);
    const [, data] = repo.createMessage.mock.calls[0];
    expect(data).toMatchObject({ tenantId: 't1', entryId: null, reservationId: null, channel: 'WHATSAPP', kind: 'STAFF_ROSTER', toE164: '+919876500201', locale: 'en' });
    expect(data.body).toContain('Meera');
    expect(data.body).toContain('Fri 20 Nov 19:00-02:00 Main bar');
    expect(data.body).not.toContain('{');
  });
  it('sends a pre-rendered body as is', async () => {
    const { svc, repo } = setup();
    await svc.enqueueStaff(tx, { tenantId: 't1', toE164: '+919876500201', body: 'Your week' });
    expect(repo.createMessage.mock.calls[0][1].body).toBe('Your week');
  });
  it('does nothing when WhatsApp is disabled for the outlet or the number is empty', async () => {
    const a = setup({ ...DEFAULT_QUEUE_CONFIG, whatsapp: { enabled: false } });
    expect(await a.svc.enqueueStaff(tx, { tenantId: 't1', outletId: 'o1', toE164: '+919876500201', vars })).toBe(false);
    expect(a.repo.createMessage).not.toHaveBeenCalled();
    const b = setup();
    expect(await b.svc.enqueueStaff(tx, { tenantId: 't1', toE164: '', vars })).toBe(false);
  });
});
