import { fakeSupportRepo } from './support-test-kit';
import { TicketsService } from './tickets.service';

const auth: any = { tenantId: 't1', outletId: 'o1', userId: 'u1' };

function setup() {
  const kit = fakeSupportRepo();
  const health = {
    snapshot: jest.fn(async () => ({
      takenAt: '2026-12-08T10:00:00.000Z',
      events: [{ message: 'Printer failed' }],
      health: { overall: 'WARN', tiles: [{ key: 'printers', status: 'WARN', text: 'x' }] },
      versions: [{ deviceId: 'd1', appVersion: '1.4.2' }],
    })),
  };
  const audit = { log: jest.fn(async () => undefined) };
  const alerts = { raise: jest.fn(async () => undefined) };
  const svc = new TicketsService(kit.repo, health as never, audit as never, alerts as never);
  return { ...kit, svc, health, audit, alerts };
}

describe('TicketsService', () => {
  it('a tenant ticket is P3, numbered from the global sequence and carries the snapshot', async () => {
    const s = setup();
    s.tickets.push({ id: 'old', tenantId: 'other', number: 4830, status: 'CLOSED' });
    const t: any = await s.svc.create(auth, { subject: 'Printer 9876543210 stuck', description: 'since lunch' });
    expect(t).toMatchObject({ priority: 'P3', status: 'OPEN', source: 'TENANT', number: 4831, displayNumber: '#4831', tenantId: 't1', createdById: 'u1' });
    expect(t.subject).not.toContain('9876543210');
    expect(t.attachments).toMatchObject({ health: { overall: 'WARN' }, events: [{ message: 'Printer failed' }], versions: [{ appVersion: '1.4.2' }] });
    const t2: any = await s.svc.create(auth, { subject: 'Second' });
    expect(t2.number).toBe(4832);
  });

  it('lists and reads only the tenant\'s own tickets, with notes', async () => {
    const s = setup();
    const mine: any = await s.svc.create(auth, { subject: 'Mine' });
    s.tickets.push({ id: 'x', tenantId: 'other', number: 1, subject: 'Theirs', status: 'OPEN' });
    expect((await s.svc.list(auth)).data.map((t: any) => t.id)).toEqual([mine.id]);
    expect((await s.svc.get(auth, mine.id) as any).notes).toHaveLength(1);
    await expect(s.svc.get(auth, 'x')).rejects.toMatchObject({ status: 404 });
  });

  it('notes: tenant note reopens a waiting ticket; closed tickets refuse notes', async () => {
    const s = setup();
    const t: any = await s.svc.create(auth, { subject: 'Mine' });
    s.tickets[0].status = 'WAITING_CUSTOMER';
    await s.svc.addNote(auth, t.id, 'Here is more: a@b.com');
    expect(s.tickets[0].status).toBe('IN_PROGRESS');
    expect(s.notes[s.notes.length - 1]).toMatchObject({ authorKind: 'TENANT', body: expect.not.stringContaining('a@b.com') });
    s.tickets[0].status = 'CLOSED';
    await expect(s.svc.addNote(auth, t.id, 'late')).rejects.toMatchObject({ status: 409 });
  });

  it('platform reply notifies the tenant; close sets resolution, message, closedAt and notifies', async () => {
    const s = setup();
    const t: any = await s.svc.create(auth, { subject: 'Mine' });
    await s.svc.platformNote('pu1', t.id, 'Looking into it');
    expect(s.tickets[0].status).toBe('IN_PROGRESS');
    expect(s.notifications[s.notifications.length - 1]).toMatchObject({ tenantId: 't1', type: 'support', permissionKey: 'support.manage' });
    await s.svc.close('pu1', t.id, { resolution: 'Replaced cable', customerMessage: 'All fixed, thanks' });
    expect(s.tickets[0]).toMatchObject({ status: 'CLOSED', resolution: 'Replaced cable', customerMessage: 'All fixed, thanks' });
    expect(s.tickets[0].closedAt).toBeInstanceOf(Date);
    expect(s.notifications[s.notifications.length - 1]).toMatchObject({ title: expect.stringContaining('closed'), body: 'All fixed, thanks' });
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'SUPPORT_TICKET_CLOSE', tenantId: 't1' }));
    await expect(s.svc.close('pu1', t.id, { resolution: 'x', customerMessage: 'y' })).rejects.toMatchObject({ status: 409 });
  });

  it('priority and status changes; CLOSED must go through close()', async () => {
    const s = setup();
    const t: any = await s.svc.create(auth, { subject: 'Mine' });
    await s.svc.setPriority('pu1', t.id, 'P2');
    expect(s.tickets[0].priority).toBe('P2');
    await s.svc.setStatus('pu1', t.id, 'WAITING_CUSTOMER');
    expect(s.tickets[0].status).toBe('WAITING_CUSTOMER');
    await expect(s.svc.setStatus('pu1', t.id, 'CLOSED')).rejects.toMatchObject({ status: 400 });
    await s.svc.assign('pu1', t.id, 'pu9');
    expect(s.tickets[0].assignedToId).toBe('pu9');
  });

  it('an auto incident is one P1 ticket at a time and raises an alert once', async () => {
    const s = setup();
    const first = await s.svc.createIncident('t1', 'High error rate', '30 errors');
    expect(first).toMatchObject({ priority: 'P1', source: 'AUTO_INCIDENT', status: 'OPEN' });
    expect(await s.svc.createIncident('t1', 'High error rate', '40 errors')).toBeNull();
    expect(s.alerts.raise).toHaveBeenCalledTimes(1);
    expect(s.alerts.raise).toHaveBeenCalledWith(expect.objectContaining({ kind: 'INCIDENT', severity: 'P1', tenantId: 't1' }));
    s.tickets[0].status = 'CLOSED';
    expect(await s.svc.createIncident('t1', 'High error rate', 'again')).not.toBeNull();
  });
});
