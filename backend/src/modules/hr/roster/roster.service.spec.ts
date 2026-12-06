import { auth, build, codeOf, detailsOf, NOW, pinClock, viewOnly, WEEK } from '../hr-test-kit';

pinClock();

const shiftBody = (over: any = {}) => ({ staffId: 's-meera', date: '2026-11-20', templateId: 'tp-late', stationId: 'st-main', ...over });

describe('RosterService.createShift', () => {
  it('creates a DRAFT from a template: overnight instants, break and views in outlet time', async () => {
    const s = build();
    const v = await s.roster.createShift(shiftBody(), auth);
    expect(v).toMatchObject({ date: '2026-11-20', startTime: '19:00', endTime: '02:00', overnight: true, breakMinutes: 30, status: 'DRAFT', minutes: 390 });
    expect(v.template).toEqual({ id: 'tp-late', name: 'Late' });
    expect(v.station).toEqual({ id: 'st-main', name: 'Main bar' });
    expect(v.startAt).toBe('2026-11-20T13:30:00.000Z');
    expect(v.endAt).toBe('2026-11-20T20:30:00.000Z');
  });

  it('accepts custom times with their own break, and validates them', async () => {
    const s = build();
    const v = await s.roster.createShift({ staffId: 's-arun', date: '2026-11-19', startTime: '10:00', endTime: '14:00', breakMinutes: 0 }, auth);
    expect(v).toMatchObject({ startTime: '10:00', endTime: '14:00', overnight: false, minutes: 240, template: null });
    expect(await codeOf(s.roster.createShift({ staffId: 's-arun', date: '2026-11-18' }, auth))).toBe('TIME_INVALID');
    expect(await codeOf(s.roster.createShift({ staffId: 's-arun', date: '2026-11-18', startTime: '10:00', endTime: '10:00' }, auth))).toBe('TIME_INVALID');
    expect(await codeOf(s.roster.createShift({ staffId: 's-arun', date: '2026-11-18', startTime: '10:00', endTime: '11:00', breakMinutes: 90 }, auth))).toBe('BREAK_INVALID');
    expect(await codeOf(s.roster.createShift(shiftBody({ staffId: 'nope' }), auth))).toBe('STAFF_NOT_FOUND');
  });

  it('refuses a day of approved leave (ON_LEAVE) but not pending leave', async () => {
    const s = build();
    s.w.addLeave('ravi', '2026-11-21', '2026-11-21', { typeKey: 'sick', status: 'APPROVED' });
    expect(await codeOf(s.roster.createShift(shiftBody({ staffId: 's-ravi', date: '2026-11-21' }), auth))).toBe('ON_LEAVE');
    s.w.addLeave('ravi', '2026-11-22', '2026-11-22', { status: 'PENDING' });
    const v = await s.roster.createShift(shiftBody({ staffId: 's-ravi', date: '2026-11-22' }), auth);
    expect(v.status).toBe('DRAFT');
  });

  it('refuses overlapping shifts (SHIFT_OVERLAP) but allows back to back', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20', '16:00', '00:00');
    expect(await codeOf(s.roster.createShift(shiftBody({ templateId: undefined, startTime: '23:00', endTime: '03:00' }), auth))).toBe('SHIFT_OVERLAP');
    const v = await s.roster.createShift(shiftBody({ templateId: undefined, startTime: '00:00', endTime: '04:00', date: '2026-11-21' }), auth);
    expect(v.startTime).toBe('00:00');
  });

  it('refuses over the weekly limit (OVER_WEEKLY_HOURS) unless forced, and audits the force', async () => {
    const s = build();
    s.w.profiles.find((p) => p.id === 's-meera').maxWeeklyHours = 10;
    s.w.addShift('meera', '2026-11-16', '16:00', '00:00'); // 7.5 h
    expect(await codeOf(s.roster.createShift(shiftBody(), auth))).toBe('OVER_WEEKLY_HOURS');
    expect(await detailsOf(s.roster.createShift(shiftBody(), auth))).toEqual({ scheduledMinutes: 450 + 390, limitMinutes: 600 });
    expect(s.w.audits).toHaveLength(0);
    const v = await s.roster.createShift(shiftBody({ force: true }), auth);
    expect(v.status).toBe('DRAFT');
    expect(s.w.audits).toHaveLength(1);
    expect(s.w.audits[0]).toMatchObject({ action: 'hr.shift.force', entity: 'Shift', actorId: 'u-lena', tenantId: 't1' });
    expect(s.w.audits[0].metadata).toMatchObject({ rule: 'OVER_WEEKLY_HOURS', limitMinutes: 600 });
  });

  it('does not let force override leave or overlap, and force needs EDIT', async () => {
    const s = build();
    s.w.addLeave('ravi', '2026-11-21', '2026-11-21', { status: 'APPROVED' });
    expect(await codeOf(s.roster.createShift(shiftBody({ staffId: 's-ravi', date: '2026-11-21', force: true }), auth))).toBe('ON_LEAVE');
    s.w.profiles.find((p) => p.id === 's-meera').maxWeeklyHours = 1;
    expect(await codeOf(s.roster.createShift(shiftBody({ force: true }), viewOnly))).toBe('FORCE_NOT_ALLOWED');
  });
});

describe('RosterService.updateShift and cancelShift', () => {
  it('sends a changed PUBLISHED shift back to DRAFT and cancels its open swap', async () => {
    const s = build();
    const sh = s.w.addShift('meera', '2026-11-20', '16:00', '00:00');
    s.w.swaps.push({ id: 'sw1', outletId: 'o1', shiftId: sh.id, fromStaffId: 's-meera', toStaffId: 's-arun', status: 'OFFERED', createdAt: NOW, updatedAt: NOW });
    const v = await s.roster.updateShift(sh.id, { templateId: 'tp-late', stationId: 'st-main' }, auth);
    expect(v).toMatchObject({ startTime: '19:00', endTime: '02:00', status: 'DRAFT' });
    expect(s.w.swaps[0].status).toBe('CANCELLED');
  });

  it('is a no-op when nothing changes and refuses cancelled shifts', async () => {
    const s = build();
    const sh = s.w.addShift('meera', '2026-11-20', '16:00', '00:00');
    const v = await s.roster.updateShift(sh.id, { startTime: '16:00', endTime: '00:00' }, auth);
    expect(v.status).toBe('PUBLISHED');
    await s.roster.cancelShift(sh.id, auth);
    expect(await codeOf(s.roster.updateShift(sh.id, { note: 'x' }, auth))).toBe('SHIFT_CANCELLED');
  });

  it('re-checks overlap on edit, excluding the shift itself', async () => {
    const s = build();
    const a = s.w.addShift('meera', '2026-11-20', '16:00', '00:00');
    s.w.addShift('meera', '2026-11-21', '16:00', '00:00');
    expect(await codeOf(s.roster.updateShift(a.id, { date: '2026-11-21' }, auth))).toBe('SHIFT_OVERLAP');
    const ok = await s.roster.updateShift(a.id, { startTime: '17:00' }, auth);
    expect(ok.startTime).toBe('17:00');
  });

  it('cancel marks CANCELLED, notifies the holder of a published shift only', async () => {
    const s = build();
    const pub = s.w.addShift('meera', '2026-11-20');
    const draft = s.w.addShift('arun', '2026-11-20', '16:00', '00:00', { status: 'DRAFT' });
    expect((await s.roster.cancelShift(pub.id, auth)).status).toBe('CANCELLED');
    await s.roster.cancelShift(draft.id, auth);
    expect(s.w.notifications).toHaveLength(1);
    expect(s.w.notifications[0]).toMatchObject({ userId: 'u-meera', type: 'alert' });
    expect(await codeOf(s.roster.cancelShift('nope', auth))).toBe('SHIFT_NOT_FOUND');
  });
});

describe('RosterService.roster (week view)', () => {
  it('lists hours, over hours, draft/published flags, and Mondays the week', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20', '19:00', '02:00');
    s.w.addShift('arun', '2026-11-21', '16:00', '00:00', { status: 'DRAFT' });
    s.w.addShift('ravi', '2026-11-21', '16:00', '00:00', { status: 'CANCELLED' });
    const r = await s.roster.roster({ weekStart: '2026-11-18' }, auth);
    expect(r.weekStart).toBe(WEEK);
    const meera = r.staff.find((x) => x.name === 'Meera')!;
    expect(meera.minutes).toBe(390);
    expect(meera.overHours).toBe(0);
    expect(meera.shifts).toHaveLength(1);
    expect(r.staff.find((x) => x.name === 'Ravi')!.shifts).toHaveLength(0);
    expect(r.published).toBe(true);
    expect(r.hasDraftChanges).toBe(true);
    expect(r.days).toHaveLength(7);
  });

  it('flags hours over the staff weekly limit', async () => {
    const s = build();
    s.w.profiles.find((p) => p.id === 's-meera').maxWeeklyHours = 5;
    s.w.addShift('meera', '2026-11-20', '19:00', '02:00');
    const r = await s.roster.roster({ weekStart: WEEK }, auth);
    expect(r.staff.find((x) => x.name === 'Meera')!.overHours).toBe(1.5);
  });

  it('labour cost % uses the same-weekday forecast and counts uncosted staff', async () => {
    const s = build();
    // Fridays 20 Oct .. 6 Nov 2026 are the four previous Fridays' d-28..d-7 of 20 Nov: net 10,000 each
    for (const d of ['2026-10-23', '2026-10-30', '2026-11-06', '2026-11-13']) s.w.addOrder(`${d}T14:00:00Z`, 10_000, 0);
    s.w.addShift('meera', '2026-11-20', '16:00', '00:00'); // 7.5 h x 260 = 1950
    s.w.addShift('lena', '2026-11-20', '16:00', '00:00'); // no hourly cost
    const r = await s.roster.roster({ weekStart: WEEK }, auth);
    const fri = r.days.find((d) => d.date === '2026-11-20')!;
    expect(fri.forecastSales).toBe(10_000);
    expect(fri.scheduledCost).toBe(1950);
    expect(r.labourCostPercent).toBe(19.5);
    expect(r.uncostedStaff).toBe(1);
  });

  it('labour % is null without any forecast', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20');
    const r = await s.roster.roster({ weekStart: WEEK }, auth);
    expect(r.labourCostPercent).toBeNull();
    expect(r.days.every((d) => d.forecastSales === null)).toBe(true);
  });

  it('rejects a bad date', async () => {
    expect(await codeOf(build().roster.roster({ weekStart: 'x' }, auth))).toBe('DATE_INVALID');
  });
});

describe('RosterService.copyWeek', () => {
  it('copies as DRAFT and skips inactive staff, leave and overlaps', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20', '19:00', '02:00', { templateId: 'tp-late', stationId: 'st-main' });
    s.w.addShift('ravi', '2026-11-21', '16:00', '00:00');
    s.w.addShift('daniel', '2026-11-22', '16:00', '00:00');
    s.w.addShift('arun', '2026-11-16', '16:00', '00:00');
    s.w.addShift('arun', '2026-11-23', '17:00', '01:00'); // already in the target week: overlap
    s.w.addShift('sam', '2026-11-17', '16:00', '00:00', { status: 'CANCELLED' });
    s.w.profiles.find((p) => p.id === 's-daniel').active = false;
    s.w.addLeave('ravi', '2026-11-28', '2026-11-28', { status: 'APPROVED' });
    const r = await s.roster.copyWeek({ fromWeekStart: WEEK, toWeekStart: '2026-11-23' }, auth);
    expect(r.created).toBe(1);
    expect(r.skipped).toEqual([
      { staffId: 's-arun', date: '2026-11-23', reason: 'OVERLAP' },
      { staffId: 's-ravi', date: '2026-11-28', reason: 'ON_LEAVE' },
      { staffId: 's-daniel', date: '2026-11-29', reason: 'INACTIVE' },
    ]);
    const copied = s.w.shifts.find((x) => x.staffId === 's-meera' && x.date.toISOString().startsWith('2026-11-27'))!;
    expect(copied).toMatchObject({ status: 'DRAFT', templateId: 'tp-late', stationId: 'st-main', breakMinutes: 30 });
    expect(copied.startAt.toISOString()).toBe('2026-11-27T13:30:00.000Z');
    expect(copied.endAt.toISOString()).toBe('2026-11-27T20:30:00.000Z');
  });

  it('validates the weeks', async () => {
    const s = build();
    expect(await codeOf(s.roster.copyWeek({ fromWeekStart: WEEK, toWeekStart: WEEK }, auth))).toBe('WEEK_INVALID');
    expect(await codeOf(s.roster.copyWeek({ fromWeekStart: '2026-11-17', toWeekStart: '2026-11-23' }, auth))).toBe('WEEK_INVALID');
  });
});

describe('RosterService.publish', () => {
  it('publishes drafts, notifies each affected person, and queues WhatsApp only with consent, phone and the switch on', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20', '19:00', '02:00', { status: 'DRAFT', stationId: 'st-main' });
    s.w.addShift('meera', '2026-11-21', '16:00', '00:00', { status: 'PUBLISHED' });
    s.w.addShift('daniel', '2026-11-20', '16:00', '00:00', { status: 'DRAFT' }); // no consent
    s.w.addShift('lena', '2026-11-20', '16:00', '00:00', { status: 'DRAFT' });
    s.w.users.find((u) => u.id === 'u-lena').phone = null; // no phone
    s.w.addShift('ravi', '2026-11-20', '16:00', '00:00', { status: 'PUBLISHED' }); // untouched: not notified
    const r = await s.roster.publish({ weekStart: '2026-11-18' }, auth);
    expect(r.published).toBe(3);
    expect(r.notified).toBe(3);
    expect(r.whatsapp).toBe(1);
    expect(r.skippedWhatsapp).toEqual([
      { staffId: 's-daniel', name: 'Daniel', reason: 'NO_CONSENT' },
      { staffId: 's-lena', name: 'Lena', reason: 'NO_PHONE' },
    ]);
    expect(s.w.shifts.every((x) => x.status === 'PUBLISHED')).toBe(true);
    expect(s.w.messages).toHaveLength(1);
    expect(s.w.messages[0]).toMatchObject({ kind: 'STAFF_ROSTER', toE164: '+919876500201', tenantId: 't1' });
    expect(s.w.messages[0].vars.shifts).toBe('Fri 20 Nov 19:00-02:00 · Main bar\nSat 21 Nov 16:00-00:00');
    expect(s.w.notifications.map((n) => n.userId).sort()).toEqual(['u-daniel', 'u-lena', 'u-meera']);
  });

  it('sends nothing to WhatsApp when publishViaWhatsapp is off, and reports a disabled outlet channel', async () => {
    const a = build();
    a.w.config.publishViaWhatsapp = false;
    a.w.addShift('meera', '2026-11-20', '16:00', '00:00', { status: 'DRAFT' });
    const r1 = await a.roster.publish({ weekStart: WEEK }, auth);
    expect(r1).toMatchObject({ published: 1, notified: 1, whatsapp: 0 });
    expect(a.messaging.enqueueStaff).not.toHaveBeenCalled();

    const b = build();
    b.w.whatsappEnabled = false;
    b.w.addShift('meera', '2026-11-20', '16:00', '00:00', { status: 'DRAFT' });
    const r2 = await b.roster.publish({ weekStart: WEEK }, auth);
    expect(r2.whatsapp).toBe(0);
    expect(r2.skippedWhatsapp).toEqual([{ staffId: 's-meera', name: 'Meera', reason: 'WHATSAPP_DISABLED' }]);
  });

  it('does nothing for a week without drafts', async () => {
    const s = build();
    s.w.addShift('meera', '2026-11-20');
    expect(await s.roster.publish({ weekStart: WEEK }, auth)).toEqual({ published: 0, notified: 0, whatsapp: 0, skippedWhatsapp: [] });
  });
});

describe('RosterService.cover', () => {
  it('ranks same-role people who are free, on no leave and under their hours, fewest hours first', async () => {
    const s = build();
    const ravi = s.w.addShift('ravi', '2026-11-21', '16:00', '00:00');
    s.w.addShift('lena', '2026-11-16', '16:00', '00:00'); // 7.5 h earlier in the week
    const r = await s.roster.cover(ravi.id, auth);
    expect(r.data.map((c) => c.name)).toEqual(['Lena']);
    expect(r.data[0]).toMatchObject({ roleKey: 'cashier', weeklyMinutes: 450, maxWeeklyHours: 48 });
  });

  it('excludes people rostered that day, on leave, over the limit, or of another role', async () => {
    const s = build();
    const meera = s.w.addShift('meera', '2026-11-21', '16:00', '00:00');
    s.w.addShift('sam', '2026-11-21', '16:00', '00:00');
    expect((await s.roster.cover(meera.id, auth)).data).toEqual([]);
    s.w.shifts.pop();
    s.w.addLeave('sam', '2026-11-21', '2026-11-21', { status: 'APPROVED' });
    expect((await s.roster.cover(meera.id, auth)).data).toEqual([]);
    s.w.leaves.pop();
    s.w.profiles.find((p) => p.id === 's-sam').maxWeeklyHours = 5;
    expect((await s.roster.cover(meera.id, auth)).data).toEqual([]);
    s.w.profiles.find((p) => p.id === 's-sam').maxWeeklyHours = 48;
    expect((await s.roster.cover(meera.id, auth)).data.map((c) => c.name)).toEqual(['Sam']);
    expect(await codeOf(s.roster.cover('nope', auth))).toBe('SHIFT_NOT_FOUND');
  });
});
