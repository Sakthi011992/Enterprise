import { Prisma } from '@prisma/client';
import { BillShareService, MAX_SENDS_PER_BILL, RESEND_GUARD_MS } from './bill-share.service';
import { PUBLIC_BILL_LIMIT, PublicBillLimiter } from './public-bill.limiter';

const D = (v: number) => new Prisma.Decimal(v);
const auth: any = { tenantId: 't1', outletId: 'o1', userId: 'u1' };
const TOKEN = 'a'.repeat(32);

function setup(over: { order?: any; invoice?: any; customerPhone?: string | null; messages?: any[]; payments?: any[] } = {}) {
  const order: any = {
    id: 'ord1', tenantId: 't1', outletId: 'o1', orderNumber: 'A-1', type: 'TAKEAWAY', source: 'POS', status: 'PAID', covers: 1,
    createdAt: new Date(), heldAt: null, billedAt: null, paidAt: null, note: 'VIP, be careful', ecoTax: false, customerId: 'c1',
    subtotal: D(500), discountTotal: D(0), serviceCharge: D(0), taxAmount: D(40), taxBreakdown: [{ name: 'CGST', rate: '2.50', amount: '20.00' }],
    roundOff: D(0), grandTotal: D(540), tipTotal: D(0), invoiceNumber: 'INV-1', ...over.order,
  };
  const item = (name: string, status: string) => ({
    id: name, productId: 'p', comboId: null, productName: name, variantId: null, variantName: 'Large', seat: null, quantity: 2, status,
    modifiers: [], note: null, price: D(250), grossAmount: D(500), discountAmount: D(0), taxAmount: D(40), lineTotal: D(540), happyHourPercent: null, taxBreakdown: null, sentAt: null,
  });
  const payment = { id: 'pay', paymentMethod: 'UPI', amount: D(540), tipAmount: D(0), tendered: null, changeGiven: null, reference: 'UTR-SECRET', seat: null, status: 'SUCCESS', createdAt: new Date() };
  const bundle = { order, items: [item('Biryani', 'SENT'), item('Removed', 'VOIDED')], discounts: [], payments: over.payments ?? [payment] };
  const invoice = over.invoice === undefined ? { id: 'inv1', orderId: 'ord1', invoiceNumber: 'INV-1', grandTotal: D(540), publicToken: null, issuedAt: new Date(), status: 'ISSUED' } : over.invoice;
  const messages: any[] = over.messages ?? [];
  const repo: any = {
    transaction: (fn: any) => fn({}),
    lockInvoice: jest.fn(async () => invoice),
    setToken: jest.fn(async (_tx: any, _id: string, t: string) => void (invoice.publicToken = t)),
    billMessages: jest.fn(async () => messages),
    createBillMessage: jest.fn(async (_tx: any, d: any) => {
      const m = { id: `m${messages.length + 1}`, status: 'QUEUED', createdAt: new Date(), ...d };
      messages.unshift(m);
      return m;
    }),
    customerPhone: jest.fn(async () => (over.customerPhone === undefined ? '+919800000001' : over.customerPhone)),
    outletName: jest.fn(async () => 'Hop House'),
    invoiceByToken: jest.fn(async (t: string) => (invoice && t === TOKEN ? invoice : null)),
    seller: jest.fn(async () => ({ tenantName: 'Hop Co', outlet: { name: 'Hop House', address: '1 Main St', legalName: 'Hop Pvt Ltd', gstin: '33ABC', stateCode: '33' } })),
  };
  const orders: any = {
    loadBundle: jest.fn(async () => bundle),
    viewContext: jest.fn(async () => ({ routing: new Map(), table: null, waiter: { id: 'w', name: 'Waiter Name' }, userNames: new Map(), customer: { id: 'c1', name: 'Anita P', tier: 'GOLD', pointsBalance: 4 } })),
  };
  const audit: any = { record: jest.fn(async () => undefined) };
  return { svc: new BillShareService(repo, orders, audit), repo, audit, messages, invoice };
}
const codeOf = async (p: Promise<unknown>) => p.then(() => 'OK', (e) => e.getResponse().code);

describe('BillShareService.send', () => {
  const old = process.env.WHATSAPP_DRIVER;
  afterEach(() => void (process.env.WHATSAPP_DRIVER = old ?? 'log'));

  it('queues the bill with its link and audits only a masked number', async () => {
    const s = setup();
    const r = await s.svc.send('ord1', { phone: '98765 43210', consent: true }, auth);
    expect(r).toMatchObject({ phoneMasked: '98••••••10', status: 'QUEUED', live: false });
    const saved = s.repo.createBillMessage.mock.calls[0][1];
    expect(saved).toMatchObject({ toE164: '+919876543210', orderId: 'ord1', vars: { outlet: 'Hop House', number: 'INV-1', amount: '₹540.00' } });
    expect(saved.vars.billUrl).toMatch(/\/#\/bill\/[0-9a-f]{32}$/);
    expect(saved.body).toContain(saved.vars.billUrl);
    expect(JSON.stringify(s.audit.record.mock.calls)).not.toContain('9876543210');
  });

  it("uses the customer's number when none is typed, and asks for one when there is none", async () => {
    const s = setup();
    await s.svc.send('ord1', { consent: true }, auth);
    expect(s.repo.createBillMessage.mock.calls[0][1].toE164).toBe('+919800000001');
    expect(await codeOf(setup({ customerPhone: null }).svc.send('ord1', { consent: true }, auth))).toBe('PHONE_REQUIRED');
  });

  it('needs consent and a valid number', async () => {
    expect(await codeOf(setup().svc.send('ord1', { phone: '9876543210', consent: false }, auth))).toBe('CONSENT_REQUIRED');
    expect(await codeOf(setup().svc.send('ord1', { phone: '12345', consent: true }, auth))).toBe('PHONE_INVALID');
  });

  it('refuses unpaid, aggregator, other-outlet and invoice-less orders', async () => {
    const go = (over: any) => codeOf(setup(over).svc.send('ord1', { phone: '9876543210', consent: true }, auth));
    expect(await go({ order: { status: 'BILLED' } })).toBe('BILL_NOT_PAID');
    expect(await go({ order: { status: 'VOID' } })).toBe('BILL_NOT_PAID');
    expect(await go({ order: { source: 'AGGREGATOR' } })).toBe('BILL_NOT_OURS');
    expect(await go({ order: { outletId: 'o2' } })).toBe('ORDER_NOT_FOUND');
    expect(await go({ invoice: null })).toBe('INVOICE_MISSING');
  });

  it('a double tap sends once; another number, a failed send or a later request sends again', async () => {
    const s = setup();
    const a = await s.svc.send('ord1', { phone: '9876543210', consent: true }, auth);
    const b = await s.svc.send('ord1', { phone: '9876543210', consent: true }, auth);
    expect(b.messageId).toBe(a.messageId);
    await s.svc.send('ord1', { phone: '9876543211', consent: true }, auth);
    expect(s.messages).toHaveLength(2);
    s.messages[1].status = 'FAILED';
    await s.svc.send('ord1', { phone: '9876543210', consent: true }, auth);
    s.messages[0].createdAt = new Date(Date.now() - RESEND_GUARD_MS - 1);
    await s.svc.send('ord1', { phone: '9876543210', consent: true }, auth);
    expect(s.messages).toHaveLength(4);
  });

  it('stops after the limit per bill, not counting failures', async () => {
    const past = new Date(Date.now() - 10 * RESEND_GUARD_MS);
    const sent = (status: string) => Array.from({ length: MAX_SENDS_PER_BILL }, (_, i) => ({ id: `${i}`, toE164: '+91', status, createdAt: past }));
    expect(await codeOf(setup({ messages: sent('READ') }).svc.send('ord1', { consent: true }, auth))).toBe('BILL_SEND_LIMIT');
    expect(await codeOf(setup({ messages: sent('FAILED') }).svc.send('ord1', { consent: true }, auth))).toBe('OK');
  });
});

describe('BillShareService.link', () => {
  it('keeps one link per bill and never returns the full number', async () => {
    const s = setup();
    const a = await s.svc.link('ord1', auth);
    const b = await s.svc.link('ord1', auth);
    expect(a.url).toBe(b.url);
    expect(s.repo.setToken).toHaveBeenCalledTimes(1);
    expect(a).toMatchObject({ customerPhoneMasked: '98••••••01', lastMessage: null });
    expect(JSON.stringify(a)).not.toContain('9800000001');
  });
});

describe('BillShareService.publicBill', () => {
  it('shows the bill without voided lines, staff, customer, notes or payment references', async () => {
    const v = await setup().svc.publicBill(TOKEN);
    expect(v).toMatchObject({ invoiceNumber: 'INV-1', status: 'PAID', seller: { legalName: 'Hop Pvt Ltd', gstin: '33ABC' }, totals: { grandTotal: '540.00' }, payments: [{ method: 'UPI', amount: '540.00' }] });
    expect(v.items).toEqual([{ name: 'Biryani', detail: 'Large', quantity: 2, amount: '500.00' }]);
    for (const secret of ['UTR-SECRET', 'Waiter Name', 'Anita', 'VIP']) expect(JSON.stringify(v)).not.toContain(secret);
  });

  it('marks refunded and cancelled bills', async () => {
    const pay = (amount: number, status: string) => ({ id: 'p', paymentMethod: 'CASH', amount: D(amount), tipAmount: D(0), tendered: null, changeGiven: null, reference: null, seat: null, status, createdAt: new Date() });
    expect((await setup({ payments: [pay(540, 'SUCCESS'), pay(-100, 'SUCCESS')] }).svc.publicBill(TOKEN)).status).toBe('REFUNDED');
    const s = setup();
    s.invoice.status = 'VOIDED';
    expect((await s.svc.publicBill(TOKEN)).status).toBe('CANCELLED');
  });

  it('rejects unknown and malformed tokens without a lookup for the malformed one', async () => {
    const s = setup();
    expect(await codeOf(s.svc.publicBill('b'.repeat(32)))).toBe('BILL_NOT_FOUND');
    s.repo.invoiceByToken.mockClear();
    expect(await codeOf(s.svc.publicBill('../x'))).toBe('BILL_NOT_FOUND');
    expect(s.repo.invoiceByToken).not.toHaveBeenCalled();
  });
});

describe('PublicBillLimiter', () => {
  it('limits one address per minute and starts afresh in the next', () => {
    const l = new PublicBillLimiter();
    let t = 1_000_000;
    l.now = () => t;
    for (let i = 0; i < PUBLIC_BILL_LIMIT.limit; i++) l.consume('a');
    expect(() => l.consume('a')).toThrow();
    expect(() => l.consume('b')).not.toThrow();
    t += PUBLIC_BILL_LIMIT.windowMs;
    expect(() => l.consume('a')).not.toThrow();
  });
});
