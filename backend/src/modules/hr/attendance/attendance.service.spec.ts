import { apiError } from '../../../common/filters/api-error';
import { AttendanceService } from './attendance.service';
import { at, auth, cfg, codeOf, configSvc, D, ev, FakeAttendanceRepo, shift, STAFF } from './attendance-test-kit';

const meeraAuth = { ...auth, userId: STAFF.meera.userId };

function setup(config = cfg()) {
  const repo = new FakeAttendanceRepo();
  repo.shifts = [
    shift('sh-meera', 's-meera', '2026-11-20', '19:00', '02:00'),
    shift('sh-arun', 's-arun', '2026-11-20', '19:00', '02:00'),
    shift('sh-ravi', 's-ravi', '2026-11-20', '16:00', '00:00'),
  ];
  const pinOwners: Record<string, string> = { '1357': STAFF.meera.userId, '2468': STAFF.arun.userId };
  const authSvc = {
    verifyPinAmong: jest.fn(async (_actor: string, pin: string, ids: string[]) => {
      const owner = pinOwners[pin];
      if (!owner || !ids.includes(owner)) throw apiError(401, 'PIN_INVALID', 'Incorrect PIN', { attemptsLeft: 2 });
      return owner;
    }),
  };
  const audit = { record: jest.fn(async () => undefined) };
  const svc = new AttendanceService(repo as any, configSvc(config), authSvc as any, audit as any);
  return { svc, repo, authSvc, audit };
}

describe('clock', () => {
  it('IN matches the nearest roster shift: on time, then late N min', async () => {
    const { svc, repo } = setup();
    const a = await svc.clock(meeraAuth, { action: 'IN' }, at('18:52'));
    expect(a).toMatchObject({ action: 'IN', status: 'ON_SHIFT', lateMinutes: 0, workedMinutes: 0 });
    expect(a.staff.name).toBe('Meera');
    expect(repo.events[0]).toMatchObject({ shiftId: 'sh-meera', source: 'APP', type: 'CLOCK_IN' });

    const b = await svc.clock({ ...auth, userId: STAFF.arun.userId }, { action: 'IN' }, at('19:14'));
    expect(b).toMatchObject({ status: 'LATE', lateMinutes: 14 });
  });

  it('IN with no shift within 4 hours is unscheduled (no shift id) and still on shift', async () => {
    const { svc, repo } = setup();
    const r = await svc.clock({ ...auth, userId: STAFF.lena.userId }, { action: 'IN' }, at('18:00'));
    expect(r.status).toBe('ON_SHIFT');
    expect(repo.events[0].shiftId).toBeNull();
  });

  it('the exit test: break, clock-out at 02:05 gives 6 h 43 m worked; every event carries the shift', async () => {
    const { svc, repo } = setup();
    await svc.clock(meeraAuth, { action: 'IN' }, at('18:52'));
    const onBreak = await svc.clock(meeraAuth, { action: 'BREAK_START' }, at('22:00'));
    expect(onBreak.status).toBe('ON_BREAK');
    await svc.clock(meeraAuth, { action: 'BREAK_END' }, at('22:30'));
    const out = await svc.clock(meeraAuth, { action: 'OUT' }, at('02:05', '2026-11-21'));
    expect(out).toMatchObject({ status: 'DONE', workedMinutes: 6 * 60 + 43 });
    expect(repo.events.map((e) => e.shiftId)).toEqual(['sh-meera', 'sh-meera', 'sh-meera', 'sh-meera']);
  });

  it('refuses out-of-order actions with CLOCK_SEQUENCE 409', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.clock(meeraAuth, { action: 'OUT' }, at('19:00')))).code).toBe('CLOCK_SEQUENCE');
    expect((await codeOf(svc.clock(meeraAuth, { action: 'BREAK_START' }, at('19:00')))).code).toBe('CLOCK_SEQUENCE');
    await svc.clock(meeraAuth, { action: 'IN' }, at('19:00'));
    const again = await codeOf(svc.clock(meeraAuth, { action: 'IN' }, at('19:01')));
    expect(again).toMatchObject({ status: 409, code: 'CLOCK_SEQUENCE', details: { state: 'IN', action: 'IN' } });
    expect((await codeOf(svc.clock(meeraAuth, { action: 'BREAK_END' }, at('19:02')))).code).toBe('CLOCK_SEQUENCE');
    await svc.clock(meeraAuth, { action: 'BREAK_START' }, at('20:00'));
    expect((await codeOf(svc.clock(meeraAuth, { action: 'OUT' }, at('20:01')))).code).toBe('CLOCK_SEQUENCE');
    expect((await codeOf(svc.clock(meeraAuth, { action: 'BREAK_START' }, at('20:02')))).code).toBe('CLOCK_SEQUENCE');
  });

  it('a session left open past shift end + 4 h does not block the next clock-in', async () => {
    const { svc, repo } = setup();
    await svc.clock(meeraAuth, { action: 'IN' }, at('19:00'));
    // next evening, 08:00 on the 21st is past 02:00 + 4 h: the old session is "missing"
    const r = await svc.clock(meeraAuth, { action: 'IN' }, at('08:00', '2026-11-21'));
    expect(r.action).toBe('IN');
    expect(repo.events).toHaveLength(2);
  });

  it('refuses a user without a staff profile', async () => {
    const { svc } = setup();
    const r = await codeOf(svc.clock({ ...auth, userId: 'u-nobody' }, { action: 'IN' }, at('19:00')));
    expect(r).toMatchObject({ status: 404, code: 'STAFF_PROFILE_NOT_FOUND' });
  });

  it('with a PIN it acts for the PIN owner, matched among the active staff of the outlet', async () => {
    const { svc, repo, authSvc } = setup();
    repo.staff = repo.staff.map((s) => (s.id === 's-lena' ? { ...s, active: false } : s));
    const r = await svc.clock(auth, { action: 'IN', pin: '1357' }, at('18:52'));
    expect(r.staff.id).toBe('s-meera');
    expect(repo.events[0]).toMatchObject({ staffId: 's-meera', source: 'PIN' });
    const [actor, pin, ids] = authSvc.verifyPinAmong.mock.calls[0];
    expect(actor).toBe('u-mgr');
    expect(pin).toBe('1357');
    expect(ids).toEqual(expect.arrayContaining([STAFF.meera.userId, STAFF.arun.userId]));
    expect(ids).not.toContain(STAFF.lena.userId);
  });

  it('a wrong PIN records nothing and surfaces the lockout error from the PIN check', async () => {
    const { svc, repo } = setup();
    const r = await codeOf(svc.clock(auth, { action: 'IN', pin: '0000' }, at('19:00')));
    expect(r).toMatchObject({ status: 401, code: 'PIN_INVALID', details: { attemptsLeft: 2 } });
    expect(repo.events).toHaveLength(0);
  });
});

describe('today', () => {
  it('shows on shift, late N min, absent, and an unrostered person who clocked in', async () => {
    const { svc, repo } = setup();
    const now = at('19:20');
    repo.events = [
      ev('s-meera', 'CLOCK_IN', at('18:52'), { shiftId: 'sh-meera' }),
      ev('s-arun', 'CLOCK_IN', at('19:14'), { shiftId: 'sh-arun' }),
      ev('s-lena', 'CLOCK_IN', at('18:30')),
    ];
    repo.stationOf.set('sh-meera', 'st-bar');
    repo.stations.set('st-bar', 'Main bar');
    const { date, rows } = await svc.today(auth, now);
    expect(date).toBe('2026-11-20');
    const by = (name: string) => rows.find((r) => r.staff.name === name)!;
    expect(by('Ravi')).toMatchObject({ status: 'ABSENT' }); // 16:00 shift, past 16:15
    expect(by('Meera')).toMatchObject({ status: 'ON_SHIFT', lateMinutes: 0 });
    expect(by('Meera').shift?.station).toEqual({ id: 'st-bar', name: 'Main bar' });
    expect(by('Arun')).toMatchObject({ status: 'LATE', lateMinutes: 14 });
    expect(by('Lena')).toMatchObject({ status: 'ON_SHIFT', shift: null });
    // roster order first (Ravi 16:00, then 19:00 shifts by name), unrostered last
    expect(rows.map((r) => r.staff.name)).toEqual(['Ravi', 'Arun', 'Meera', 'Lena']);
  });

  it('after midnight the board still shows the evening that started the day before', async () => {
    const { svc, repo } = setup();
    repo.events = [ev('s-meera', 'CLOCK_IN', at('18:52'), { shiftId: 'sh-meera' })];
    const { date, rows } = await svc.today(auth, at('01:00', '2026-11-21'));
    expect(date).toBe('2026-11-20');
    expect(rows.find((r) => r.staff.name === 'Meera')!.status).toBe('ON_SHIFT');
  });

  it('approved leave without a clock-in reads ON_LEAVE', async () => {
    const { svc, repo } = setup();
    repo.leaves = [{ id: 'l1', staffId: 's-ravi', typeKey: 'sick', fromDate: '2026-11-20', toDate: '2026-11-20', days: D(1), status: 'APPROVED' }];
    const { rows } = await svc.today(auth, at('19:20'));
    expect(rows.find((r) => r.staff.name === 'Ravi')!.status).toBe('ON_LEAVE');
  });
});

describe('range', () => {
  it('lists days with worked time, overtime and the missing / late / absent / edited flags', async () => {
    const { svc, repo } = setup();
    repo.shifts = [
      shift('m', 's-meera', '2026-11-20', '19:00', '02:00'),
      shift('a', 's-arun', '2026-11-19', '19:00', '02:00'),
      shift('r', 's-ravi', '2026-11-21', '19:00', '02:00'),
    ];
    repo.events = [
      ev('s-meera', 'CLOCK_IN', at('18:52'), { shiftId: 'm' }),
      ev('s-meera', 'BREAK_START', at('22:00'), { shiftId: 'm' }),
      ev('s-meera', 'BREAK_END', at('22:30'), { shiftId: 'm' }),
      ev('s-meera', 'CLOCK_OUT', at('02:05', '2026-11-21'), { shiftId: 'm', source: 'MANAGER', editedById: 'u-mgr', editReason: 'fix' }),
      ev('s-arun', 'CLOCK_IN', at('19:14', '2026-11-19'), { shiftId: 'a' }),
      ev('s-arun', 'CLOCK_OUT', at('01:00', '2026-11-20'), { shiftId: 'a' }),
      ev('s-lena', 'CLOCK_IN', at('18:00', '2026-11-22')),
    ];
    const r = await svc.range(auth, { from: '2026-11-16', to: '2026-11-22' }, at('12:00', '2026-11-23'));
    expect(r.days.map((d) => [d.date, d.staff.name])).toEqual([
      ['2026-11-22', 'Lena'],
      ['2026-11-21', 'Ravi'],
      ['2026-11-20', 'Meera'],
      ['2026-11-19', 'Arun'],
    ]);
    const by = (n: string) => r.days.find((d) => d.staff.name === n)!;
    expect(by('Lena').flags).toMatchObject({ missingClockOut: true, absent: false });
    expect(by('Ravi').flags).toMatchObject({ absent: true, missingClockOut: false });
    expect(by('Ravi').status).toBe('ABSENT');
    expect(by('Meera')).toMatchObject({ workedMinutes: 403, breakMinutes: 30, overtimeMinutes: 0 });
    expect(by('Meera').flags.edited).toBe(true);
    expect(by('Arun').flags).toMatchObject({ late: true, edited: false });
    expect(by('Arun').workedMinutes).toBe(5 * 60 + 46);
    expect(by('Meera').events).toHaveLength(4);
  });

  it('can be limited to one staff member and validates the range', async () => {
    const { svc, repo } = setup();
    repo.events = [ev('s-meera', 'CLOCK_IN', at('18:00')), ev('s-meera', 'CLOCK_OUT', at('20:00')), ev('s-arun', 'CLOCK_IN', at('18:00')), ev('s-arun', 'CLOCK_OUT', at('20:00'))];
    const r = await svc.range(auth, { from: '2026-11-20', to: '2026-11-20', staffId: 's-meera' }, at('12:00', '2026-11-21'));
    expect(r.days.map((d) => d.staff.name)).toEqual(['Meera']);
    expect((await codeOf(svc.range(auth, { from: '2026-11-21', to: '2026-11-20' }))).code).toBe('RANGE_INVALID');
    expect((await codeOf(svc.range(auth, { from: '2026-01-01', to: '2026-12-31' }))).code).toBe('RANGE_TOO_LARGE');
  });

  it('daily overtime shows on the day, weekly overtime on the last worked day', async () => {
    const { svc, repo } = setup();
    repo.shifts = [];
    repo.events = [ev('s-meera', 'CLOCK_IN', at('10:00', '2026-11-17')), ev('s-meera', 'CLOCK_OUT', at('21:00', '2026-11-17'))]; // 11 h
    const r = await svc.range(auth, { from: '2026-11-17', to: '2026-11-17' }, at('12:00', '2026-11-18'));
    expect(r.days[0]).toMatchObject({ workedMinutes: 660, overtimeMinutes: 120 });
  });
});

describe('manager edits (void + insert, audited)', () => {
  const NOW = at('09:00', '2026-11-21');

  function withOpenShift() {
    const s = setup();
    s.repo.events = [ev('s-meera', 'CLOCK_IN', at('18:52'), { shiftId: 'sh-meera' })];
    return s;
  }

  it('adds a missing clock-out as a MANAGER event on the same shift, with who and why', async () => {
    const { svc, repo, audit } = withOpenShift();
    const r = await svc.addEvent(auth, { staffId: 's-meera', type: 'CLOCK_OUT', at: at('02:05', '2026-11-21').toISOString(), reason: 'Forgot to clock out' }, NOW);
    expect(r.event).toMatchObject({ type: 'CLOCK_OUT', source: 'MANAGER', editedById: 'u-mgr', editReason: 'Forgot to clock out' });
    expect(repo.events[1].shiftId).toBe('sh-meera');
    expect(audit.record).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ action: 'attendance.event.add', actorId: 'u-mgr' }));
    // the day is now complete: no missing clock-out left
    const range = await svc.range(auth, { from: '2026-11-20', to: '2026-11-20' }, NOW);
    expect(range.days.find((d) => d.staff.name === 'Meera')!.flags.missingClockOut).toBe(false);
  });

  it('refuses a future time, a missing reason and an unknown staff member', async () => {
    const { svc } = withOpenShift();
    const body = { staffId: 's-meera', type: 'CLOCK_OUT' as const, at: at('02:05', '2026-11-21').toISOString(), reason: 'x' };
    expect((await codeOf(svc.addEvent(auth, { ...body, at: at('23:00', '2026-11-21').toISOString(), reason: 'Forgot' }, NOW))).code).toBe('EVENT_IN_FUTURE');
    expect((await codeOf(svc.addEvent(auth, { ...body, reason: ' a ' }, NOW))).code).toBe('REASON_REQUIRED');
    expect((await codeOf(svc.addEvent(auth, { ...body, staffId: 'nope', reason: 'Forgot' }, NOW))).code).toBe('STAFF_NOT_FOUND');
  });

  it('an edit voids the old event and inserts a new MANAGER event; the old row is kept', async () => {
    const { svc, repo, audit } = withOpenShift();
    const old = repo.events[0];
    const r = await svc.editEvent(auth, old.id, { at: at('18:45').toISOString(), reason: 'Clocked in early, PIN pad was down' }, NOW);
    expect(r.voidedId).toBe(old.id);
    expect(old.voidedAt).toEqual(NOW);
    expect(repo.events).toHaveLength(2);
    expect(repo.events[1]).toMatchObject({ type: 'CLOCK_IN', source: 'MANAGER', editedById: 'u-mgr', shiftId: 'sh-meera' });
    expect(repo.events[1].at).toEqual(at('18:45'));
    expect(audit.record).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ action: 'attendance.event.edit', metadata: expect.objectContaining({ voidedId: old.id }) }));
  });

  it('editing a voided or unknown event fails', async () => {
    const { svc, repo } = withOpenShift();
    const old = repo.events[0];
    await svc.editEvent(auth, old.id, { at: at('18:45').toISOString(), reason: 'fix it' }, NOW);
    expect((await codeOf(svc.editEvent(auth, old.id, { at: at('18:40').toISOString(), reason: 'again' }, NOW))).code).toBe('EVENT_VOIDED');
    expect((await codeOf(svc.editEvent(auth, 'missing', { at: at('18:40').toISOString(), reason: 'again' }, NOW))).code).toBe('EVENT_NOT_FOUND');
  });
});

describe('mark leave', () => {
  const NOW = at('12:00');

  it('creates approved leave for the day and cancels that day\'s shift', async () => {
    const { svc, repo, audit } = setup();
    const r = await svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'sick' }, NOW);
    expect(r).toMatchObject({ leave: { staffId: 's-ravi', typeKey: 'sick', date: '2026-11-20', days: 1, status: 'APPROVED' }, cancelledShifts: 1 });
    expect(repo.shifts.find((s) => s.id === 'sh-ravi')!.status).toBe('CANCELLED');
    expect(repo.leaves).toHaveLength(1);
    expect(audit.record).toHaveBeenCalled();
  });

  it('checks the balance (entitled + adjusted - approved) for paid types', async () => {
    const { svc, repo } = setup();
    repo.balances = [{ staffId: 's-ravi', typeKey: 'sick', year: 2026, entitled: D(1), adjusted: D(0) }];
    await svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'sick' }, NOW);
    const r = await codeOf(svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-21', typeKey: 'sick' }, NOW));
    expect(r).toMatchObject({ status: 409, code: 'INSUFFICIENT_BALANCE', details: { typeKey: 'sick', available: 0 } });
  });

  it('uses the configured entitlement when the staff member has no balance row', async () => {
    const { svc } = setup(cfg({ leaveTypes: [{ key: 'casual', name: 'Casual', perYear: 0, paid: true }] }));
    expect((await codeOf(svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'casual' }, NOW))).code).toBe('INSUFFICIENT_BALANCE');
  });

  it('skips the balance check for unpaid leave types', async () => {
    const { svc } = setup(cfg({ leaveTypes: [{ key: 'lop', name: 'Loss of pay', perYear: 0, paid: false }] }));
    const r = await svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'lop' }, NOW);
    expect(r.leave.typeKey).toBe('lop');
  });

  it('refuses an unknown type, an unknown staff member and a day already on approved leave', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'nope' }, NOW))).code).toBe('LEAVE_TYPE_UNKNOWN');
    expect((await codeOf(svc.markLeave(auth, { staffId: 'x', date: '2026-11-20', typeKey: 'sick' }, NOW))).code).toBe('STAFF_NOT_FOUND');
    await svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'sick' }, NOW);
    expect((await codeOf(svc.markLeave(auth, { staffId: 's-ravi', date: '2026-11-20', typeKey: 'casual' }, NOW))).code).toBe('LEAVE_OVERLAP');
  });
});
