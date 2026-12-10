/** In-memory fake of DiagnosticsRepository for specs. Mirrors the real filters (tenant, fingerprint window, severity). */
export type FakeEvent = Record<string, any>;

export function fakeDiagRepo(seed: { consent?: Record<string, any>; session?: Record<string, any> | null } = {}) {
  const events: FakeEvent[] = [];
  const consents: Record<string, any> = { ...(seed.consent ?? {}) };
  let session: any = seed.session ?? null;
  const audits: any[] = [];
  const checkRuns: any[] = [];
  const devices: any[] = [];
  const counters = { staleOutbox: 0, staleSync: 0, channels: 0 };
  let lastWa: any = null;
  const repo: any = {
    findConsent: jest.fn(async (t: string) => consents[t] ?? null),
    upsertConsent: jest.fn(async (t: string, level: string, fullUntil: Date | null, by: string | null) => {
      consents[t] = { tenantId: t, level, fullUntil, updatedById: by };
      return consents[t];
    }),
    activeSession: jest.fn(async (t: string, now: Date) =>
      session && session.tenantId === t && session.status === 'ACTIVE' && session.endsAt > now ? session : null),
    endActiveSessions: jest.fn(async (t: string) => {
      let count = 0;
      if (session && session.tenantId === t) {
        session = { ...session, status: 'ENDED' };
        count = 1;
      }
      return { count };
    }),
    addAudit: jest.fn(async (...a: any[]) => audits.push(a)),
    findRecentByFingerprint: jest.fn(async (t: string, fp: string, since: Date) =>
      events.filter((e) => e.tenantId === t && e.fingerprint === fp && e.lastSeenAt >= since).sort((a, b) => +b.lastSeenAt - +a.lastSeenAt)[0] ?? null),
    createEvent: jest.fn(async (d: FakeEvent) => {
      const row = { id: `e${events.length + 1}`, status: 'OPEN', ...d };
      events.push(row);
      return row;
    }),
    bumpEvent: jest.fn(async (id: string, now: Date) => {
      const e = events.find((x) => x.id === id)!;
      e.count += 1;
      e.lastSeenAt = now;
      return e;
    }),
    listEvents: jest.fn(async (t: string, q: any) => {
      const order = ['DEBUG', 'INFO', 'WARN', 'ERROR'];
      return events
        .filter((e) => e.tenantId === t)
        .filter((e) => !q.since || e.lastSeenAt >= q.since)
        .filter((e) => !q.after || e.lastSeenAt > q.after)
        .filter((e) => !q.minSeverity || order.indexOf(e.severity) >= order.indexOf(q.minSeverity))
        .filter((e) => !q.deviceId || e.deviceId === q.deviceId)
        .sort((a, b) => +b.lastSeenAt - +a.lastSeenAt)
        .slice(0, q.take);
    }),
    sumEvents: jest.fn(async (t: string, source: string, severity: string, since: Date) =>
      events.filter((e) => e.tenantId === t && e.source === source && e.severity === severity && e.lastSeenAt >= since).reduce((n, e) => n + e.count, 0)),
    sumEventsByCode: jest.fn(async () => 0),
    deviceNames: jest.fn(async () => devices.map((d) => ({ id: d.id, name: d.name }))),
    findDevice: jest.fn(async (t: string, id: string) => devices.find((d) => d.id === id && d.tenantId === t) ?? null),
    updateDevice: jest.fn(async (id: string, data: any) => Object.assign(devices.find((d) => d.id === id)!, data)),
    listDevices: jest.fn(async (t: string) => devices.filter((d) => d.tenantId === t && d.isActive !== false)),
    countFailedPrintJobs: jest.fn(async () => 0),
    countOfflinePrinters: jest.fn(async () => 0),
    countFailedWhatsapp: jest.fn(async () => 0),
    lastWhatsappOut: jest.fn(async () => lastWa),
    countStaleOutbox: jest.fn(async () => counters.staleOutbox),
    countChannels: jest.fn(async () => counters.channels),
    countStaleSyncJobs: jest.fn(async () => counters.staleSync),
    countFailedSyncJobs: jest.fn(async () => 0),
    ping: jest.fn(async () => undefined),
    activeTenantIds: jest.fn(async () => [{ id: 't1' }]),
    createCheckRuns: jest.fn(async (rows: any[]) => {
      checkRuns.push(...rows);
      return { count: rows.length };
    }),
    recentChecks: jest.fn(async (t: string, since: Date) =>
      checkRuns.filter((r) => r.tenantId === t && r.createdAt >= since).sort((a, b) => +b.createdAt - +a.createdAt)),
    countOutboxPending: jest.fn(async () => 3),
    countSyncPending: jest.fn(async () => 2),
  };
  return {
    repo,
    events,
    consents,
    audits,
    checkRuns,
    devices,
    counters,
    setSession: (s: any) => (session = s),
    setLastWhatsapp: (w: any) => (lastWa = w),
  };
}
