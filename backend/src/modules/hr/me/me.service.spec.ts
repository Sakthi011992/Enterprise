import { authOf, build, codeOf, D, pinClock } from '../hr-test-kit';

pinClock();

const meera = authOf('u-meera');
const at = (t: string) => new Date(`2026-11-20T${t}:00+05:30`);
/** Friday 20 Nov 2026, Meera's Late shift 19:00-02:00 (published). */
function friday() {
  const s = build();
  const sh = s.w.addShift('meera', '2026-11-20', '19:00', '02:00', { templateId: 'tp-late', stationId: 'st-main' });
  const ev = (type: string, time: string) => s.w.events.push({ id: `e-${s.w.events.length}`, staffId: 's-meera', type, at: at(time), voidedAt: null, createdAt: at(time) });
  return { s, sh, ev };
}

describe('MeService', () => {
  it('404 NOT_STAFF without an active profile', async () => {
    const s = build();
    expect(await codeOf(s.me.me(authOf('u-nobody')))).toBe('NOT_STAFF');
    s.w.profiles.find((p) => p.id === 's-lena').active = false;
    expect(await codeOf(s.me.me(authOf('u-lena')))).toBe('NOT_STAFF');
    expect(await codeOf(s.me.colleagues(authOf('u-nobody')))).toBe('NOT_STAFF');
    expect(await codeOf(s.me.requestLeave({ typeKey: 'casual', fromDate: '2026-11-30', toDate: '2026-11-30' }, authOf('u-nobody')))).toBe('NOT_STAFF');
  });

  it('shows today, clocked in on time, with upcoming published shifts only', async () => {
    const { s, ev } = friday();
    s.w.addShift('meera', '2026-11-21', '19:00', '02:00');
    s.w.addShift('meera', '2026-11-22', '16:00', '00:00', { status: 'DRAFT' });
    s.w.addShift('meera', '2026-12-10', '16:00', '00:00'); // beyond 14 days
    s.w.addShift('arun', '2026-11-21', '16:00', '00:00'); // someone else's
    ev('CLOCK_IN', '18:52');
    const m = await s.me.me(meera, at('19:30'));
    expect(m.staff).toMatchObject({ id: 's-meera', name: 'Meera', roleKey: 'bartender' });
    expect(m.today.shift).toMatchObject({ startTime: '19:00', endTime: '02:00', station: { name: 'Main bar' } });
    expect(m.today.status).toEqual({ status: 'ON_SHIFT', lateMinutes: 0 });
    expect(m.today.clockedInAt).toBe(at('18:52').toISOString());
    expect(m.today.onBreak).toBe(false);
    expect(m.upcoming.map((u) => u.date)).toEqual(['2026-11-21']);
  });

  it('reports late, on break, absent and the after-midnight business day', async () => {
    const { s, ev } = friday();
    expect((await s.me.me(meera, at('19:10'))).today.status).toEqual({ status: 'LATE', lateMinutes: 10 });
    expect((await s.me.me(meera, at('19:20'))).today.status).toEqual({ status: 'ABSENT', lateMinutes: 0 });
    ev('CLOCK_IN', '19:00');
    ev('BREAK_START', '22:00');
    const m = await s.me.me(meera, at('22:10'));
    expect(m.today.status?.status).toBe('ON_BREAK');
    expect(m.today.onBreak).toBe(true);
    // 01:00 on Saturday is still Friday's business day
    expect((await s.me.me(meera, new Date('2026-11-20T20:00:00Z'))).today.shift).not.toBeNull();
  });

  it('has no today block without a shift or session', async () => {
    const s = build();
    const m = await s.me.me(authOf('u-lena'));
    expect(m.today).toEqual({ shift: null, status: null, clockedInAt: null, onBreak: false });
  });

  it('reads tips this week from a DRAFT or LOCKED pool (amount + adjustment), else 0', async () => {
    const { s } = friday();
    expect((await s.me.me(meera, at('12:00'))).tipsThisWeek).toBe(0);
    s.w.tipPools.push({ weekStart: new Date('2026-11-16T00:00:00Z'), status: 'DRAFT', lines: [{ staffId: 's-meera', amount: D('3320.00'), adjustment: D(100) }] });
    expect((await s.me.me(meera, at('12:00'))).tipsThisWeek).toBe(3420);
    expect((await s.me.me(authOf('u-arun'), at('12:00'))).tipsThisWeek).toBe(0);
  });

  it('returns balances, pending leave and swaps split into outgoing and incoming', async () => {
    const { s, sh } = friday();
    s.w.addBalance('meera', 'casual', 8);
    s.w.addLeave('meera', '2026-11-30', '2026-11-30', { days: 1 });
    await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    const m = await s.me.me(meera, at('12:00'));
    expect(m.leaveBalances.find((b) => b.typeKey === 'casual')).toMatchObject({ available: 8, afterPending: 7 });
    expect(m.pendingLeave).toHaveLength(1);
    expect(m.pendingLeave[0].clash).toBeNull();
    expect(m.swaps.outgoing).toHaveLength(1);
    expect(m.swaps.incoming).toHaveLength(0);
    const a = await s.me.me(authOf('u-arun'), at('12:00'));
    expect(a.swaps.incoming[0]).toMatchObject({ status: 'OFFERED', from: { name: 'Meera' }, to: { id: 's-arun' } });
  });

  it('colleagues: a plain array of active staff without the caller', async () => {
    const s = build();
    s.w.profiles.find((p) => p.id === 's-daniel').active = false;
    const list = await s.me.colleagues(meera);
    expect(Array.isArray(list)).toBe(true);
    expect(list.map((c: any) => c.name)).toEqual(['Sam', 'Arun', 'Priya', 'Ravi', 'Lena']);
    expect(list[0]).toMatchObject({ id: 's-sam', roleKey: 'bartender' });
    expect(JSON.stringify(list)).not.toContain('phone');
  });
});
