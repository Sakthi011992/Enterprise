import { AttendanceJobsService, localTimeLabel } from './attendance-jobs.service';
import { at, cfg, configSvc, ev, FakeAttendanceRepo, shift } from './attendance-test-kit';

function setup(config = cfg()) {
  const repo = new FakeAttendanceRepo();
  repo.shifts = [shift('sh-ravi', 's-ravi', '2026-11-20', '16:00', '00:00')];
  const notifications = {
    notify: jest.fn(async (n: any) => {
      repo.notifications.push(n);
      return ['u-mgr', 'u-hr'];
    }),
  };
  const jobs = new AttendanceJobsService(repo as any, configSvc(config), notifications as any);
  return { jobs, repo, notifications };
}

describe('absent job', () => {
  it('alerts managers and HR at start + 15 minutes with no clock-in, once', async () => {
    const { jobs, notifications } = setup();
    expect((await jobs.runJobs(at('16:14'))).alerted).toBe(0);
    expect((await jobs.runJobs(at('16:15'))).alerted).toBe(1);
    const n = notifications.notify.mock.calls[0][0];
    expect(n).toMatchObject({
      tenantId: 't1',
      outletId: 'o1',
      permissionKey: 'hr.attendance',
      type: 'alert',
      title: 'Ravi absent · 4:00 pm shift',
      data: { kind: 'HR_ABSENT', shiftId: 'sh-ravi', staffId: 's-ravi' },
    });
    expect((await jobs.runJobs(at('16:20'))).alerted).toBe(0); // already alerted
    expect(notifications.notify).toHaveBeenCalledTimes(1);
  });

  it('does not alert when the person clocked in (even early), or when the shift is cancelled', async () => {
    const early = setup();
    early.repo.events = [ev('s-ravi', 'CLOCK_IN', at('15:50'), { shiftId: 'sh-ravi' })];
    expect((await early.jobs.runJobs(at('16:30'))).alerted).toBe(0);
    const cancelled = setup();
    cancelled.repo.shifts[0].status = 'CANCELLED';
    expect((await cancelled.jobs.runJobs(at('16:30'))).alerted).toBe(0);
  });

  it('follows the configured absent-after minutes', async () => {
    const { jobs } = setup(cfg({ absentAfterMinutes: 30 }));
    expect((await jobs.runJobs(at('16:20'))).alerted).toBe(0);
    expect((await jobs.runJobs(at('16:30'))).alerted).toBe(1);
  });

  it('ignores shifts that started more than 6 hours ago (no replay after a restart)', async () => {
    const { jobs } = setup();
    expect((await jobs.runJobs(at('23:00'))).alerted).toBe(0);
  });

  it('is not counted when nobody is there to receive it, and tries again next pass', async () => {
    const { jobs, notifications } = setup();
    notifications.notify.mockResolvedValueOnce([]);
    expect((await jobs.runJobs(at('16:20'))).alerted).toBe(0);
    expect((await jobs.runJobs(at('16:25'))).alerted).toBe(1);
  });

  it('a failing alert does not stop the others', async () => {
    const { jobs, repo, notifications } = setup();
    repo.shifts.push(shift('sh-meera', 's-meera', '2026-11-20', '16:00', '00:00'));
    notifications.notify.mockRejectedValueOnce(new Error('boom'));
    expect((await jobs.runJobs(at('16:20'))).alerted).toBe(1);
  });
});

describe('localTimeLabel', () => {
  it('formats the outlet-local time as "4:00 pm"', () => {
    expect(localTimeLabel(at('16:00'), 'Asia/Kolkata')).toBe('4:00 pm');
    expect(localTimeLabel(at('00:05', '2026-11-21'), 'Asia/Kolkata')).toBe('12:05 am');
  });
});
