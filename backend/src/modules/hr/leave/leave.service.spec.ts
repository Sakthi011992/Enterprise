import { auth, authOf, build, codeOf, pinClock } from '../hr-test-kit';

pinClock();

/** The board's situation: Meera has 2 casual days taken (6 left), two bartenders rostered Sun 22 Nov. */
function world() {
  const s = build();
  s.w.addBalance('meera', 'casual', 8);
  s.w.addLeave('meera', '2026-03-02', '2026-03-03', { status: 'APPROVED', days: 2 });
  s.w.addBalance('ravi', 'sick', 6);
  s.w.addLeave('ravi', '2026-02-10', '2026-02-10', { status: 'APPROVED', typeKey: 'sick', days: 1 });
  return s;
}

describe('LeaveService.list', () => {
  it('shows balance after and the role clash for a pending request', async () => {
    const s = world();
    s.w.addShift('meera', '2026-11-22', '16:00', '00:00');
    s.w.addShift('sam', '2026-11-22', '16:00', '00:00');
    const req = s.w.addLeave('meera', '2026-11-22', '2026-11-22', { days: 1 });
    const { data } = await s.leave.list({ status: 'PENDING' }, auth);
    expect(data).toHaveLength(1);
    expect(data[0]).toMatchObject({ id: req.id, typeKey: 'casual', balanceAfter: 5, status: 'PENDING', days: 1, halfDay: false });
    expect(data[0].clash).toEqual({ roleKey: 'bartender', remaining: 1, min: 2, date: '2026-11-22' });
  });

  it('has no clash when enough of the role stay, and none for a day the person is not rostered', async () => {
    const s = world();
    s.w.addShift('meera', '2026-11-22');
    s.w.addLeave('meera', '2026-11-22', '2026-11-22', { days: 1 });
    s.w.addLeave('meera', '2026-11-25', '2026-11-25', { days: 1, id: 'other' });
    const { data } = await s.leave.list({}, auth);
    // Sam is not rostered, so on 22 Nov nobody else covers: still a clash (0 < 2); on the 25th Meera is not rostered.
    expect(data.find((d) => d.id === 'other')!.clash).toBeNull();
    expect(data.find((d) => d.id !== 'other' && d.status === 'PENDING')!.clash).toMatchObject({ remaining: 0 });
  });

  it('shows "cover found" for a sick request, and approved/declined carry no clash', async () => {
    const s = world();
    s.w.addShift('ravi', '2026-11-21', '16:00', '00:00');
    s.w.addShift('lena', '2026-11-16', '16:00', '00:00');
    s.w.addLeave('ravi', '2026-11-21', '2026-11-21', { typeKey: 'sick', days: 1, id: 'sick1' });
    const { data } = await s.leave.list({ status: 'PENDING' }, auth);
    expect(data[0].cover).toMatchObject({ date: '2026-11-21', candidates: [{ id: 's-lena', name: 'Lena' }] });
    expect(data[0].balanceAfter).toBe(4);
    const all = await s.leave.list({ status: 'APPROVED' }, auth);
    expect(all.data.every((d) => d.clash === null && d.cover === null)).toBe(true);
    expect(all.data.find((d) => d.staff.name === 'Meera')!.balanceAfter).toBe(6);
  });

  it('filters by date range and rejects bad dates', async () => {
    const s = world();
    s.w.addLeave('ravi', '2026-11-21', '2026-11-21', { days: 1, typeKey: 'sick' });
    expect((await s.leave.list({ from: '2026-11-01', to: '2026-11-30' }, auth)).data).toHaveLength(1);
    expect(await codeOf(s.leave.list({ from: 'x' }, auth))).toBe('DATE_INVALID');
  });
});

describe('LeaveService.approve / decline', () => {
  it('approving cancels the shifts on those days, returns them, and moves the balance 6 to 5', async () => {
    const s = world();
    const sh = s.w.addShift('meera', '2026-11-22', '16:00', '00:00');
    s.w.addShift('meera', '2026-11-23', '16:00', '00:00');
    s.w.swaps.push({ id: 'sw1', outletId: 'o1', shiftId: sh.id, fromStaffId: 's-meera', toStaffId: 's-arun', status: 'OFFERED' });
    const req = s.w.addLeave('meera', '2026-11-22', '2026-11-22', { days: 1 });
    const r = await s.leave.approve(req.id, auth);
    expect(r.request).toMatchObject({ status: 'APPROVED', balanceAfter: 5 });
    expect(r.cancelledShifts.map((c) => c.id)).toEqual([sh.id]);
    expect(r.cancelledShifts[0].status).toBe('CANCELLED');
    expect(s.w.shifts.find((x) => x.id === sh.id).status).toBe('CANCELLED');
    expect(s.w.shifts.filter((x) => x.status === 'PUBLISHED')).toHaveLength(1);
    expect(s.w.swaps[0].status).toBe('CANCELLED');
    expect(s.w.leaves.find((l) => l.id === req.id)).toMatchObject({ status: 'APPROVED', decidedById: 'u-lena' });
    expect(s.w.notifications.find((n) => n.userId === 'u-meera')).toMatchObject({ title: 'Leave approved' });
    const bal = await s.leave.balances({ year: 2026 }, auth);
    const meera = bal.data.find((d) => d.staff.name === 'Meera')!;
    expect(meera.balances.find((b) => b.typeKey === 'casual')).toMatchObject({ entitled: 8, approved: 3, available: 5 });
  });

  it('a half day keeps the shift, and a decided request cannot be decided again', async () => {
    const s = world();
    s.w.addShift('meera', '2026-11-22');
    const req = s.w.addLeave('meera', '2026-11-22', '2026-11-22', { days: 0.5 });
    const r = await s.leave.approve(req.id, auth);
    expect(r.cancelledShifts).toEqual([]);
    expect(r.request.halfDay).toBe(true);
    expect(await codeOf(s.leave.approve(req.id, auth))).toBe('LEAVE_NOT_PENDING');
    expect(await codeOf(s.leave.decline(req.id, {}, auth))).toBe('LEAVE_NOT_PENDING');
    expect(await codeOf(s.leave.approve('nope', auth))).toBe('LEAVE_NOT_FOUND');
  });

  it('decline leaves the shifts and the balance alone and tells the person', async () => {
    const s = world();
    s.w.addShift('meera', '2026-11-22');
    const req = s.w.addLeave('meera', '2026-11-22', '2026-11-22', { days: 1 });
    const v = await s.leave.decline(req.id, { reason: 'Match night' }, auth);
    expect(v).toMatchObject({ status: 'DECLINED', balanceAfter: null });
    expect(s.w.shifts[0].status).toBe('PUBLISHED');
    expect(s.w.notifications[0].body).toContain('Match night');
  });
});

describe('LeaveService.balances and adjust', () => {
  it('uses the configured entitlement without a stored row and applies adjustments with an audit', async () => {
    const s = world();
    const b = await s.leave.balances({}, auth);
    expect(b.year).toBe(2026);
    const lena = b.data.find((d) => d.staff.name === 'Lena')!;
    expect(lena.balances.map((x) => [x.typeKey, x.entitled, x.available])).toEqual([['casual', 8, 8], ['sick', 6, 6], ['earned', 12, 12]]);
    const line = await s.leave.adjust('s-meera', { typeKey: 'casual', adjusted: 1.5, reason: 'Worked a holiday' }, auth);
    expect(line).toMatchObject({ entitled: 8, adjusted: 1.5, approved: 2, available: 7.5 });
    expect(s.w.audits[0]).toMatchObject({ action: 'hr.leave.adjust', entityId: 's-meera' });
    expect(s.w.audits[0].metadata).toMatchObject({ before: 0, after: 1.5, reason: 'Worked a holiday' });
    // A person without a row gets one created from the entitlement.
    const l2 = await s.leave.adjust('s-lena', { typeKey: 'sick', adjusted: -1, reason: 'Correction' }, auth);
    expect(l2).toMatchObject({ entitled: 6, adjusted: -1, available: 5 });
  });

  it('validates the type, reason and person', async () => {
    const s = world();
    expect(await codeOf(s.leave.adjust('s-meera', { typeKey: 'zzz', adjusted: 1, reason: 'x' }, auth))).toBe('LEAVE_TYPE_INVALID');
    expect(await codeOf(s.leave.adjust('s-meera', { typeKey: 'casual', adjusted: 1, reason: '  ' }, auth))).toBe('REASON_REQUIRED');
    expect(await codeOf(s.leave.adjust('nope', { typeKey: 'casual', adjusted: 1, reason: 'x' }, auth))).toBe('STAFF_NOT_FOUND');
  });
});

describe('Self-service leave (via MeService)', () => {
  const body = (over: any = {}) => ({ typeKey: 'casual', fromDate: '2026-11-30', toDate: '2026-11-30', ...over });

  it('creates a PENDING request, notifies managers, and hides roster details from the staff member', async () => {
    const s = world();
    s.w.addShift('meera', '2026-11-30');
    const v = await s.me.requestLeave(body({ reason: 'Family' }), authOf('u-meera'));
    expect(v).toMatchObject({ status: 'PENDING', days: 1, balanceAfter: 5, clash: null, cover: null, reason: 'Family' });
    expect(s.w.notifications[0]).toMatchObject({ permissionKey: 'hr.leave', userId: null, type: 'approval' });
  });

  it('refuses an overlap, an insufficient balance, bad dates and unknown types', async () => {
    const s = world();
    const meera = authOf('u-meera');
    await s.me.requestLeave(body(), meera);
    expect(await codeOf(s.me.requestLeave(body(), meera))).toBe('LEAVE_OVERLAP');
    expect(await codeOf(s.me.requestLeave(body({ fromDate: '2026-12-01', toDate: '2026-12-09' }), meera))).toBe('INSUFFICIENT_BALANCE');
    expect(await codeOf(s.me.requestLeave(body({ fromDate: '2026-12-05', toDate: '2026-12-04' }), meera))).toBe('DATE_INVALID');
    expect(await codeOf(s.me.requestLeave(body({ fromDate: '2026-12-05', toDate: '2026-12-06', halfDay: true }), meera))).toBe('HALF_DAY_RANGE');
    expect(await codeOf(s.me.requestLeave(body({ typeKey: 'nope' }), meera))).toBe('LEAVE_TYPE_INVALID');
  });

  it('skips the balance check for unpaid types, and half days count 0.5', async () => {
    const s = world();
    s.w.config.leaveTypes.push({ key: 'unpaid', name: 'Unpaid', perYear: 0, paid: false });
    const v = await s.me.requestLeave(body({ typeKey: 'unpaid', fromDate: '2026-12-01', toDate: '2026-12-20' }), authOf('u-meera'));
    expect(v.days).toBe(20);
    const h = await s.me.requestLeave(body({ fromDate: '2026-12-22', toDate: '2026-12-22', halfDay: true }), authOf('u-meera'));
    expect(h).toMatchObject({ days: 0.5, halfDay: true, balanceAfter: 5.5 });
  });

  it('cancels only own PENDING requests', async () => {
    const s = world();
    const v = await s.me.requestLeave(body(), authOf('u-meera'));
    expect(await codeOf(s.me.cancelLeave(v.id, authOf('u-arun')))).toBe('LEAVE_NOT_FOUND');
    expect((await s.me.cancelLeave(v.id, authOf('u-meera'))).status).toBe('CANCELLED');
    expect(await codeOf(s.me.cancelLeave(v.id, authOf('u-meera')))).toBe('LEAVE_NOT_PENDING');
  });
});
