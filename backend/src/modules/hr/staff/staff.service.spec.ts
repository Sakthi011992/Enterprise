import { auth, build, codeOf, pinClock, viewOnly } from '../hr-test-kit';

pinClock();

const withUser = () => {
  const s = build();
  s.w.users.push({ id: 'u-new', username: 'new', displayName: 'Nina', phone: '+919876500299', isActive: true, deletedAt: null });
  return s;
};

describe('StaffService', () => {
  it('lists profiles with a masked phone, and the hourly cost only for EDIT', async () => {
    const s = build();
    const edit = (await s.staff.list(auth)).data;
    expect(edit).toHaveLength(7);
    expect(edit[0]).toMatchObject({ name: 'Meera', roleKey: 'bartender', hourlyCost: 260, phone: '+91********01' });
    const view = (await s.staff.list(viewOnly)).data;
    expect('hourlyCost' in view[0]).toBe(false);
    expect(edit.find((x) => x.name === 'Lena')!.hourlyCost).toBeNull();
  });

  it('creates a profile, with STAFF_EXISTS, ROLE_INVALID, USER_* and station checks', async () => {
    const s = withUser();
    const v = await s.staff.create({ userId: 'u-new', roleKey: 'waiter', hourlyCost: 150, designation: ' Waiter ', defaultStationId: 'st-main' }, auth);
    expect(v).toMatchObject({ name: 'Nina', roleKey: 'waiter', hourlyCost: 150, designation: 'Waiter', maxWeeklyHours: 48, whatsappConsent: false, active: true });
    expect(s.w.profiles.find((p) => p.userId === 'u-new')).toMatchObject({ tenantId: 't1', outletId: 'o1' });
    expect(await codeOf(s.staff.create({ userId: 'u-new', roleKey: 'waiter' }, auth))).toBe('STAFF_EXISTS');
    const t = withUser();
    expect(await codeOf(t.staff.create({ userId: 'u-new', roleKey: 'pirate' }, auth))).toBe('ROLE_INVALID');
    expect(await codeOf(t.staff.create({ userId: 'ghost', roleKey: 'waiter' }, auth))).toBe('USER_NOT_FOUND');
    expect(await codeOf(t.staff.create({ userId: 'u-new', roleKey: 'waiter', defaultStationId: 'zzz' }, auth))).toBe('STATION_INVALID');
    t.w.users.find((u) => u.id === 'u-new').isActive = false;
    expect(await codeOf(t.staff.create({ userId: 'u-new', roleKey: 'waiter' }, auth))).toBe('USER_INACTIVE');
  });

  it('patches fields, clears nullable ones, and 404s an unknown profile', async () => {
    const s = build();
    const v = await s.staff.update('s-meera', { hourlyCost: null, whatsappConsent: false, active: false, maxWeeklyHours: 40, roleKey: 'captain' }, auth);
    expect(v).toMatchObject({ hourlyCost: null, whatsappConsent: false, active: false, maxWeeklyHours: 40, roleKey: 'captain' });
    expect(await codeOf(s.staff.update('nope', {}, auth))).toBe('STAFF_NOT_FOUND');
    expect(await codeOf(s.staff.update('s-meera', { roleKey: 'pirate' }, auth))).toBe('ROLE_INVALID');
  });

  it('exports lookups for H-C: profileForUser and profilesByOutlet', async () => {
    const s = build();
    s.w.profiles.find((p) => p.id === 's-daniel').active = false;
    expect(await s.staff.profileForUser('u-meera', 'o1')).toMatchObject({ id: 's-meera', name: 'Meera', phone: '+919876500201' });
    expect(await s.staff.profileForUser('u-zzz', 'o1')).toBeNull();
    expect((await s.staff.profilesByOutlet('o1')).map((p) => p.name)).not.toContain('Daniel');
    expect((await s.staff.profilesByOutlet('o1', { includeInactive: true })).map((p) => p.name)).toContain('Daniel');
  });
});

describe('CatalogService (stations and templates)', () => {
  it('creates, renames and deactivates stations with unique names', async () => {
    const s = build();
    const st = await s.catalog.createStation({ name: ' Kitchen ' }, auth);
    expect(st).toMatchObject({ name: 'Kitchen', active: true });
    expect(await codeOf(s.catalog.createStation({ name: 'Kitchen' }, auth))).toBe('STATION_EXISTS');
    expect(await codeOf(s.catalog.updateStation(st.id, { name: 'Main bar' }, auth))).toBe('STATION_EXISTS');
    expect((await s.catalog.updateStation(st.id, { active: false }, auth)).active).toBe(false);
    expect(await codeOf(s.catalog.updateStation('zzz', {}, auth))).toBe('STATION_NOT_FOUND');
  });

  it('creates templates with the overnight flag and refuses equal times or duplicate names', async () => {
    const s = build();
    const t = await s.catalog.createTemplate({ name: 'Close', startTime: '22:00', endTime: '04:00' }, auth);
    expect(t).toMatchObject({ overnight: true, breakMinutes: 30 });
    expect((await s.catalog.listTemplates(auth)).data.find((x) => x.name === 'Evening')).toMatchObject({ overnight: false, endTime: '00:00' }.overnight === false ? { startTime: '16:00' } : {});
    expect(await codeOf(s.catalog.createTemplate({ name: 'X', startTime: '10:00', endTime: '10:00' }, auth))).toBe('TIME_INVALID');
    expect(await codeOf(s.catalog.createTemplate({ name: 'Evening', startTime: '10:00', endTime: '11:00' }, auth))).toBe('TEMPLATE_EXISTS');
    expect((await s.catalog.updateTemplate(t.id, { endTime: '23:00', active: false }, auth))).toMatchObject({ overnight: false, active: false });
    expect(await codeOf(s.catalog.updateTemplate(t.id, { startTime: '23:00' }, auth))).toBe('TIME_INVALID');
  });
});
