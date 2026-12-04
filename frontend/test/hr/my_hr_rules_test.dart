import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/hr/data/my_hr_repository.dart';
import 'package:pos_billing/features/hr/presentation/me/hr_me_l10n.dart';
import 'package:pos_billing/features/hr/presentation/me/my_hr_rules.dart';
import 'package:pos_billing/l10n/app_localizations_en.dart';

const _balances = [
  MyLeaveBalance(typeKey: 'casual', name: 'Casual', available: 6),
  MyLeaveBalance(typeKey: 'unpaid', name: 'Unpaid', available: 0, paid: false),
];

LeaveProblem? _check({String? type = 'casual', String from = '2026-11-30', String to = '', bool half = false}) =>
    validateLeave(typeKey: type, fromText: from, toText: to, halfDay: half, balances: _balances);

void main() {
  group('clock actions by state', () {
    test('not clocked in offers only IN', () {
      expect(clockPhaseOf(const MyToday()), ClockPhase.notIn);
      expect(clockActionsFor(ClockPhase.notIn), [ClockAction.clockIn]);
    });

    test('working offers break and OUT, on a break only BREAK_END', () {
      final working = MyToday(clockedInAt: DateTime(2026, 11, 20, 18, 52), status: AttendanceStatuses.onShift);
      expect(clockPhaseOf(working), ClockPhase.working);
      expect(clockActionsFor(ClockPhase.working), [ClockAction.breakStart, ClockAction.clockOut]);
      final onBreak = MyToday(
        clockedInAt: DateTime(2026, 11, 20, 18, 52),
        status: AttendanceStatuses.onBreak,
        onBreak: true,
      );
      expect(clockPhaseOf(onBreak), ClockPhase.onBreak);
      expect(clockActionsFor(ClockPhase.onBreak), [ClockAction.breakEnd]);
    });

    test('done and late-but-in follow the events', () {
      final done = MyToday(clockedInAt: DateTime(2026, 11, 20, 18, 52), status: AttendanceStatuses.done);
      expect(clockPhaseOf(done), ClockPhase.notIn);
      final late = MyToday(clockedInAt: DateTime(2026, 11, 20, 19, 14), status: AttendanceStatuses.late, lateMinutes: 14);
      expect(clockPhaseOf(late), ClockPhase.working);
    });
  });

  group('leave validation', () {
    test('needs a type and a first day', () {
      expect(_check(type: null), LeaveProblem.typeMissing);
      expect(_check(from: ''), LeaveProblem.fromMissing);
    });

    test('dates must be real and in order', () {
      expect(_check(from: '30/11/2026'), LeaveProblem.invalidDate);
      expect(_check(from: '2026-02-30'), LeaveProblem.invalidDate);
      expect(_check(from: '2026-11-30', to: '2026-11-29'), LeaveProblem.rangeInvalid);
    });

    test('a half day is a single day', () {
      expect(_check(half: true), isNull);
      expect(_check(half: true, to: '2026-12-01'), LeaveProblem.halfDayRange);
    });

    test('the balance is checked for paid types only', () {
      expect(_check(to: '2026-12-05'), isNull); // 6 days = balance
      expect(_check(to: '2026-12-06'), LeaveProblem.insufficient);
      expect(_check(type: 'unpaid', to: '2026-12-30'), isNull);
    });
  });

  test('leave days are inclusive and half days are 0.5', () {
    expect(leaveDaysOf(DateTime(2026, 11, 30), DateTime(2026, 11, 30)), 1);
    expect(leaveDaysOf(DateTime(2026, 11, 30), DateTime(2026, 12, 2)), 3);
    expect(leaveDaysOf(DateTime(2026, 11, 30), DateTime(2026, 11, 30), halfDay: true), 0.5);
    expect(formatDays(2), '2');
    expect(formatDays(0.5), '0.5');
  });

  test('time and duration text', () {
    expect(formatHm('19:00'), '7:00 pm');
    expect(formatHm('19:00', short: true), '7 pm');
    expect(formatHm('00:00', short: true), '12 am');
    expect(formatHm('02:30', short: true), '2:30 am');
    expect(formatHm('soon'), 'soon');
    expect(splitMinutes(403), (hours: 6, minutes: 43));
    expect(splitMinutes(-5), (hours: 0, minutes: 0));
  });

  group('error messages', () {
    final l = AppLocalizationsEn();

    test('known codes map to friendly lines', () {
      String msg(String code, {Map<String, dynamic>? details, int status = 409}) =>
          hrMeErrorMessage(l, ApiError(status: status, code: code, message: 'raw', details: details));
      expect(msg('INSUFFICIENT_BALANCE'), l.hr_me_err_insufficient);
      expect(msg('LEAVE_OVERLAP'), l.hr_me_err_overlap);
      expect(msg('CLOCK_SEQUENCE'), l.hr_me_err_sequence);
      expect(msg('PIN_INVALID', details: {'attemptsLeft': 3}, status: 401), 'Wrong PIN. 3 attempts left.');
      expect(msg('PIN_INVALID', details: {'attemptsLeft': 1}, status: 401), 'Wrong PIN. 1 attempt left.');
      expect(msg('PIN_INVALID', status: 401), 'Wrong PIN.');
    });

    test('lockout counts the minutes left', () {
      final now = DateTime(2026, 11, 20, 19, 0);
      final until = now.add(const Duration(minutes: 15)).toUtc().toIso8601String();
      final text = hrMeErrorMessage(
        l,
        ApiError(status: 423, code: 'PIN_LOCKED', message: 'raw', details: {'lockedUntil': until}),
        now: now,
      );
      expect(text, 'Too many wrong PINs. Try again in 15 min.');
      expect(
        hrMeErrorMessage(l, const ApiError(status: 423, code: 'PIN_LOCKED', message: 'raw')),
        l.hr_me_err_pin_locked_plain,
      );
    });

    test('network, forbidden, unknown and non-API errors', () {
      expect(hrMeErrorMessage(l, const ApiError(status: 0, message: 'x')), l.hr_me_err_network);
      expect(hrMeErrorMessage(l, const ApiError(status: 403, message: 'no')), l.hr_me_err_forbidden);
      expect(hrMeErrorMessage(l, const ApiError(status: 400, message: 'Bad dates')), 'Bad dates');
      expect(hrMeErrorMessage(l, StateError('bug')), l.hr_me_err_generic);
    });

    test('clock toast reads On time, Late N min and the worked time', () {
      ClockResult r(String action, {String status = '', int late = 0, int worked = 0}) => ClockResult(
            staffName: 'Meera',
            action: action,
            status: status,
            lateMinutes: late,
            workedMinutes: worked,
          );
      expect(hrMeClockToast(l, r('IN', status: 'ON_SHIFT')), 'Meera clocked in · On time');
      expect(hrMeClockToast(l, r('IN', status: 'LATE', late: 14)), 'Meera clocked in · Late 14 min');
      expect(hrMeClockToast(l, r('OUT', worked: 403)), 'Meera clocked out · Worked 6 h 43 m');
      expect(hrMeClockToast(l, r('OUT', worked: 43)), 'Meera clocked out · Worked 43 m');
      expect(hrMeClockToast(l, r('BREAK_START')), 'Meera is on a break');
      expect(hrMeClockToast(l, r('BREAK_END')), 'Meera is back from the break');
    });
  });

  group('wire models', () {
    test('GET /hr/me parses, tolerating strings, nulls and missing keys', () {
      final me = MyHr.fromJson({
        'staff': {'id': 'sp-1', 'userId': 'u-1', 'name': 'Meera', 'roleKey': 'bartender'},
        'today': {
          'shift': {
            'id': 's1',
            'date': '2026-11-20',
            'startTime': '19:00',
            'endTime': '02:00',
            'overnight': true,
            'template': {'id': 't', 'name': 'Late'},
            'station': {'id': 'st', 'name': 'Main bar'},
            'breakMinutes': 30,
            'minutes': 390,
          },
          'status': {'status': 'LATE', 'lateMinutes': 14},
          'clockedInAt': '2026-11-20T13:44:00.000Z',
          'onBreak': false,
        },
        'upcoming': [
          {'id': 's2', 'date': '2026-11-21T00:00:00.000Z', 'startTime': '19:00', 'endTime': '02:00'},
        ],
        'tipsThisWeek': '3420',
        'leaveBalances': [
          {'typeKey': 'casual', 'name': 'Casual', 'entitled': '8.0', 'adjusted': '-2.0'},
        ],
        'pendingLeave': [
          {'id': 'l1', 'typeKey': 'casual', 'fromDate': '2026-11-30', 'toDate': '2026-11-30', 'days': '1.0'},
        ],
        'swaps': [
          {'id': 'w1', 'shiftId': 's2', 'fromStaffId': 'sp-1', 'toStaffId': 'sp-2', 'status': 'OFFERED'},
          {'id': 'w2', 'shiftId': 's9', 'fromStaffId': 'sp-2', 'toStaffId': 'sp-1', 'status': 'OFFERED'},
        ],
      });
      expect(me.staff.name, 'Meera');
      expect(me.today.shift?.stationName, 'Main bar');
      expect(me.today.status, AttendanceStatuses.late);
      expect(me.today.lateMinutes, 14);
      expect(me.today.clockedInAt, isNotNull);
      expect(me.upcoming.single.date, '2026-11-21');
      expect(me.tipsThisWeek, '3420.00');
      expect(me.balanceOf('casual')?.available, 6);
      expect(me.pendingLeave.single.days, 1);
      expect(me.openSwapFor('s2')?.id, 'w1');
      expect(me.openSwapFor('s9'), isNull); // offered by someone else
      expect(me.incomingOffers.map((s) => s.id), ['w2']);
    });

    test('an empty body still parses', () {
      final me = MyHr.fromJson({});
      expect(me.upcoming, isEmpty);
      expect(me.today.status, AttendanceStatuses.scheduled);
      expect(me.tipsThisWeek, '0.00');
    });

    test('clock result parses status as a word or an object', () {
      final a = ClockResult.fromJson({
        'staff': {'name': 'Arun'},
        'action': 'IN',
        'at': '2026-11-20T13:44:00.000Z',
        'status': 'LATE',
        'lateMinutes': 14,
        'workedMinutes': 0,
      });
      expect(a.isLate, isTrue);
      expect(a.lateMinutes, 14);
      final b = ClockResult.fromJson({
        'staff': {'name': 'Arun'},
        'action': 'OUT',
        'status': {'status': 'DONE', 'lateMinutes': 0},
        'workedMinutes': 403,
      });
      expect(b.isLate, isFalse);
      expect(b.workedMinutes, 403);
    });

    test('request bodies carry only what was filled in', () {
      expect(
        const LeaveInput(typeKey: 'casual', fromDate: '2026-11-30', toDate: '2026-11-30').toJson(),
        {'typeKey': 'casual', 'fromDate': '2026-11-30', 'toDate': '2026-11-30'},
      );
      expect(
        const LeaveInput(typeKey: 'casual', fromDate: 'a', toDate: 'a', halfDay: true, reason: 'Family').toJson(),
        {'typeKey': 'casual', 'fromDate': 'a', 'toDate': 'a', 'halfDay': true, 'reason': 'Family'},
      );
      expect(const SwapInput(shiftId: 's', toStaffId: 'p').toJson(), {'shiftId': 's', 'toStaffId': 'p'});
    });
  });
}
