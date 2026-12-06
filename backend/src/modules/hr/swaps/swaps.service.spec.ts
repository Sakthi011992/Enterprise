import { auth, authOf, build, codeOf, pinClock } from '../hr-test-kit';

pinClock();

/** Meera offers her Sun 22 Nov evening shift to Arun (the board's swap). */
function setup() {
  const s = build();
  const sh = s.w.addShift('meera', '2026-11-22', '16:00', '00:00', { templateId: 'tp-eve' });
  return { s, sh };
}
const meera = authOf('u-meera');
const arun = authOf('u-arun');

describe('swap flow', () => {
  it('offer, accept, approve moves the shift to Arun and notifies everyone', async () => {
    const { s, sh } = setup();
    const offer = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun', note: 'Family do' }, meera);
    expect(offer).toMatchObject({ status: 'OFFERED', note: 'Family do', direction: 'OUT' });
    expect(offer.from).toMatchObject({ id: 's-meera', name: 'Meera' });
    expect(offer.shift).toMatchObject({ id: sh.id, startTime: '16:00' });
    expect(s.w.notifications[0]).toMatchObject({ userId: 'u-arun' });

    const accepted = await s.me.acceptSwap(offer.id, arun);
    expect(accepted.status).toBe('ACCEPTED');
    expect(s.w.notifications.some((n) => n.permissionKey === 'hr.roster')).toBe(true);

    const done = await s.swaps.approve(offer.id, {}, auth);
    expect(done.status).toBe('APPROVED');
    expect(s.w.shifts[0]).toMatchObject({ staffId: 's-arun', status: 'PUBLISHED' });
    expect(s.w.swaps[0].decidedById).toBe('u-lena');
    const mine = await s.me.me(arun, new Date('2026-11-17T06:00:00Z'));
    expect(mine.upcoming.map((u) => u.id)).toEqual([sh.id]);
    expect(mine.swaps.incoming).toHaveLength(1);
  });

  it('the manager list defaults to open swaps and decline works from OFFERED or ACCEPTED', async () => {
    const { s, sh } = setup();
    const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    expect((await s.swaps.list({}, auth)).data.map((d) => d.id)).toEqual([o.id]);
    expect((await s.swaps.decline(o.id, auth)).status).toBe('DECLINED');
    expect((await s.swaps.list({}, auth)).data).toEqual([]);
    expect((await s.swaps.list({ status: 'DECLINED' }, auth)).data).toHaveLength(1);
    expect(await codeOf(s.swaps.decline(o.id, auth))).toBe('SWAP_NOT_OPEN');
  });

  it('approval needs the colleague to have accepted', async () => {
    const { s, sh } = setup();
    const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    expect(await codeOf(s.swaps.approve(o.id, {}, auth))).toBe('SWAP_NOT_ACCEPTED');
    expect(await codeOf(s.swaps.approve('nope', {}, auth))).toBe('SWAP_NOT_FOUND');
  });

  it('approval re-checks leave, overlap and weekly hours for the colleague', async () => {
    for (const [prep, code] of [
      [(s: any) => s.w.addLeave('arun', '2026-11-22', '2026-11-22', { status: 'APPROVED' }), 'ON_LEAVE'],
      [(s: any) => s.w.addShift('arun', '2026-11-22', '20:00', '02:00'), 'SHIFT_OVERLAP'],
      [(s: any) => (s.w.profiles.find((p: any) => p.id === 's-arun').maxWeeklyHours = 5), 'OVER_WEEKLY_HOURS'],
    ] as const) {
      const { s, sh } = setup();
      const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
      await s.me.acceptSwap(o.id, arun);
      prep(s);
      expect(await codeOf(s.swaps.approve(o.id, {}, auth))).toBe(code);
      expect(s.w.shifts[0].staffId).toBe('s-meera');
    }
  });

  it('the hours re-check can be forced and is audited', async () => {
    const { s, sh } = setup();
    const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    await s.me.acceptSwap(o.id, arun);
    s.w.profiles.find((p) => p.id === 's-arun').maxWeeklyHours = 5;
    await s.swaps.approve(o.id, { force: true }, auth);
    expect(s.w.shifts[0].staffId).toBe('s-arun');
    expect(s.w.audits[0]).toMatchObject({ action: 'hr.shift.force', entity: 'ShiftSwap' });
  });

  it('approval fails as stale when the shift was cancelled or moved after the offer', async () => {
    const { s, sh } = setup();
    const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    await s.me.acceptSwap(o.id, arun);
    sh.staffId = 's-sam';
    expect(await codeOf(s.swaps.approve(o.id, {}, auth))).toBe('SWAP_STALE');
  });
});

describe('self-service swap errors', () => {
  it('only the offerer can offer their own published, future shift to an active colleague, once', async () => {
    const { s, sh } = setup();
    expect(await codeOf(s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, arun))).toBe('SHIFT_NOT_FOUND');
    expect(await codeOf(s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-meera' }, meera))).toBe('COLLEAGUE_NOT_FOUND');
    expect(await codeOf(s.me.offerSwap({ shiftId: sh.id, toStaffId: 'zzz' }, meera))).toBe('COLLEAGUE_NOT_FOUND');
    await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    expect(await codeOf(s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-sam' }, meera))).toBe('SWAP_EXISTS');
    const draft = s.w.addShift('meera', '2026-11-23', '16:00', '00:00', { status: 'DRAFT' });
    expect(await codeOf(s.me.offerSwap({ shiftId: draft.id, toStaffId: 's-arun' }, meera))).toBe('SHIFT_NOT_PUBLISHED');
    const past = s.w.addShift('meera', '2026-11-10', '16:00', '00:00');
    expect(await codeOf(s.me.offerSwap({ shiftId: past.id, toStaffId: 's-arun' }, meera))).toBe('SHIFT_PAST');
  });

  it('only the colleague accepts or declines; the offerer can cancel while open', async () => {
    const { s, sh } = setup();
    const o = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    expect(await codeOf(s.me.acceptSwap(o.id, meera))).toBe('SWAP_NOT_FOUND');
    expect((await s.me.declineSwap(o.id, arun)).status).toBe('DECLINED');
    expect(await codeOf(s.me.acceptSwap(o.id, arun))).toBe('SWAP_NOT_OFFERED');
    expect(await codeOf(s.me.cancelSwap(o.id, meera))).toBe('SWAP_NOT_OPEN');
    const o2 = await s.me.offerSwap({ shiftId: sh.id, toStaffId: 's-arun' }, meera);
    expect((await s.me.cancelSwap(o2.id, meera)).status).toBe('CANCELLED');
  });
});
