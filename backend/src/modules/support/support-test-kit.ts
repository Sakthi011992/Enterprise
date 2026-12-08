import { fakeDiagRepo } from '../diagnostics/diagnostics-test-kit';

/** In-memory fake of SupportRepository (filters mirror the real ones: tenant, status). */
export function fakeSupportRepo() {
  const tickets: any[] = [];
  const notes: any[] = [];
  const sessions: any[] = [];
  const actions: any[] = [];
  const notifications: any[] = [];
  const flags: any[] = [];
  const consentAudit: any[] = [];
  const platformAudit: any[] = [];
  const printJobs: any[] = [];
  const printersAdmin: any = { target: null };
  const devices: any[] = [{ id: 'd1', tenantId: 't1', outletId: 'o1', name: 'POS terminal 1' }];
  const outlets = [{ id: 'o1' }, { id: 'o2' }];
  const tenants = [{ id: 't1', name: 'Your Venue', slug: 'default', isActive: true }];
  let seq = 0;
  const OPEN = ['OPEN', 'IN_PROGRESS', 'WAITING_CUSTOMER'];

  const repo: any = {
    createTicket: jest.fn(async (data: any, firstNote?: any) => {
      // number = global max + 1 (NOT per tenant)
      const t = { id: `tk${++seq}`, createdAt: new Date(), ...data, number: Math.max(4820, ...tickets.map((x) => x.number)) + 1 };
      tickets.push(t);
      if (firstNote) notes.push({ id: `n${++seq}`, ticketId: t.id, ...firstNote, createdAt: new Date() });
      return t;
    }),
    findOpenTicketBySource: jest.fn(async (tenantId: string, source: string) =>
      tickets.find((t) => t.tenantId === tenantId && t.source === source && OPEN.includes(t.status)) ?? null),
    listTickets: jest.fn(async (f: any) =>
      tickets.filter((t) => (!f.tenantId || t.tenantId === f.tenantId) && (!f.status || t.status === f.status) && (!f.priority || t.priority === f.priority))),
    findTicket: jest.fn(async (id: string, tenantId?: string) => {
      const t = tickets.find((x) => x.id === id && (!tenantId || x.tenantId === tenantId));
      return t ? { ...t, notes: notes.filter((n) => n.ticketId === id) } : null;
    }),
    updateTicket: jest.fn(async (id: string, data: any) => Object.assign(tickets.find((x) => x.id === id)!, data)),
    createNote: jest.fn(async (ticketId: string, authorKind: string, authorId: string | null, body: string) => {
      const n = { id: `n${++seq}`, ticketId, authorKind, authorId, body, createdAt: new Date() };
      notes.push(n);
      return n;
    }),
    createSession: jest.fn(async (d: any) => {
      const s = { id: `s${++seq}`, createdAt: new Date(), approvedAt: null, endsAt: null, endedAt: null, endedBy: null, approvedById: null, ...d };
      sessions.push(s);
      return s;
    }),
    findSession: jest.fn(async (id: string, tenantId?: string) => sessions.find((s) => s.id === id && (!tenantId || s.tenantId === tenantId)) ?? null),
    openSessionFor: jest.fn(async (tenantId: string) => sessions.find((s) => s.tenantId === tenantId && ['REQUESTED', 'ACTIVE'].includes(s.status)) ?? null),
    listSessions: jest.fn(async (f: any) => sessions.filter((s) => (!f.tenantId || s.tenantId === f.tenantId) && (!f.status || s.status === f.status))),
    updateSession: jest.fn(async (id: string, data: any) => Object.assign(sessions.find((s) => s.id === id)!, data)),
    expireActive: jest.fn(async (now: Date) => {
      const hit = sessions.filter((s) => s.status === 'ACTIVE' && s.endsAt <= now);
      hit.forEach((s) => Object.assign(s, { status: 'EXPIRED', endedAt: now, endedBy: 'SYSTEM' }));
      return { count: hit.length };
    }),
    expireRequested: jest.fn(async (olderThan: Date, now: Date) => {
      const hit = sessions.filter((s) => s.status === 'REQUESTED' && s.createdAt < olderThan);
      hit.forEach((s) => Object.assign(s, { status: 'EXPIRED', endedAt: now, endedBy: 'SYSTEM' }));
      return { count: hit.length };
    }),
    createAction: jest.fn(async (d: any) => {
      const a = { id: `a${++seq}`, createdAt: new Date(), ...d };
      actions.push(a);
      return a;
    }),
    listActions: jest.fn(async (tenantId: string) => actions.filter((a) => a.tenantId === tenantId)),
    upsertTenantFlag: jest.fn(async (tenantId: string, flagKey: string, enabled: boolean, reason: string, setById: string) => {
      const i = flags.findIndex((f) => f.tenantId === tenantId && f.flagKey === flagKey);
      const row = { tenantId, flagKey, enabled, reason, setById };
      if (i >= 0) flags[i] = row;
      else flags.push(row);
      return row;
    }),
    tenantOutletIds: jest.fn(async () => outlets),
    findDevice: jest.fn(async (tenantId: string, id: string) => devices.find((d) => d.id === id && d.tenantId === tenantId) ?? null),
    clearPrintQueue: jest.fn(async (tenantId: string, outletIds: string[]) => {
      const hit = printJobs.filter((j) => j.tenantId === tenantId && outletIds.includes(j.outletId) && ['QUEUED', 'SENT'].includes(j.status));
      hit.forEach((j) => (j.status = 'FAILED'));
      return { count: hit.length };
    }),
    findImpersonationTarget: jest.fn(async () => printersAdmin.target),
    createNotification: jest.fn(async (d: any) => {
      notifications.push(d);
      return d;
    }),
    consentAudit: jest.fn(async (tenantId: string) => consentAudit.filter((a) => a.tenantId === tenantId)),
    platformViews: jest.fn(async (tenantId: string) => platformAudit.filter((a) => a.tenantId === tenantId)),
    platformUserNames: jest.fn(async () => [{ id: 'pu1', name: 'Asha (support)' }]),
    tenants: jest.fn(async () => tenants),
    tenant: jest.fn(async (id: string) => tenants.find((t) => t.id === id) ?? null),
    subscriptions: jest.fn(async () => [{ tenantId: 't1', status: 'ACTIVE', plan: { key: 'enterprise', name: 'Enterprise', version: 1 } }]),
    subscriptionOf: jest.fn(async () => ({ tenantId: 't1', status: 'ACTIVE', plan: { key: 'enterprise', name: 'Enterprise', version: 1 } })),
    consents: jest.fn(async () => [{ tenantId: 't1', level: 'STANDARD' }]),
    openTicketCounts: jest.fn(async () => {
      const m = new Map<string, any>();
      for (const t of tickets.filter((x) => OPEN.includes(x.status))) {
        const e = m.get(t.tenantId) ?? { tenantId: t.tenantId, open: 0, p1: 0 };
        e.open++;
        if (t.priority === 'P1') e.p1++;
        m.set(t.tenantId, e);
      }
      return [...m.values()];
    }),
    errorCountsSince: jest.fn(async () => []),
    devicesOf: jest.fn(async () => devices.map((d) => ({ ...d, lastSeenAt: new Date(), appVersion: '1.4.2', type: 'POS_TABLET' }))),
    staleSyncJobs: jest.fn(async () => 0),
    activeTenantIds: jest.fn(async () => tenants.map((t) => ({ id: t.id }))),
  };
  return { repo, tickets, notes, sessions, actions, notifications, flags, consentAudit, platformAudit, printJobs, printersAdmin, devices };
}

export { fakeDiagRepo };
