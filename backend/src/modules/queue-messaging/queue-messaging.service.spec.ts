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
