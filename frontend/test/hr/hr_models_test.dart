import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/hr/data/hr_models.dart';

void main() {
  test('a roster row reads the staff from the row, the shifts from ShiftView', () {
    final roster = HrRoster.fromJson({
      'weekStart': '2026-11-16T00:00:00.000Z',
      'staff': [
        {
          'id': 's1',
          'userId': 'u1',
          'name': 'Meera',
          'roleKey': 'bartender',
          'designation': 'Bartender',
          'minutes': 2520,
          'overHours': false,
          'shifts': [
            {
              'id': 'sh1',
              'date': '2026-11-20',
              'startTime': '19:00',
              'endTime': '02:00',
              'overnight': true,
              'template': {'id': 't1', 'name': 'Late'},
              'station': {'id': 'st1', 'name': 'Main bar'},
              'breakMinutes': 30,
              'status': 'PUBLISHED',
              'minutes': 390,
            },
          ],
        },
      ],
      'days': [
        {'date': '2026-11-16', 'forecastSales': 52000, 'scheduledCost': '4100.00'},
      ],
      'labourCostPercent': 18.2,
      'uncostedStaff': 1,
      'published': true,
      'hasDraftChanges': false,
    });
    expect(roster.weekStart, '2026-11-16');
    final row = roster.staff.single;
    expect(row.staff.label, 'Meera · Bartender');
    expect(row.shifts.single.templateName, 'Late');
    expect(row.shifts.single.stationName, 'Main bar');
    expect(row.shifts.single.staff.id, 's1');
    expect(row.onDate('2026-11-20'), hasLength(1));
    expect(row.onDate('2026-11-21'), isEmpty);
    expect(roster.days.single.forecastSales, '52000.00');
    expect(roster.labourCostPercent, 18.2);
    expect(roster.uncostedStaff, 1);
    expect(roster.published, isTrue);
  });

  test('a cancelled shift does not count on its day', () {
    final row = HrRosterRow.fromJson({
      'id': 's1',
      'name': 'Meera',
      'shifts': [
        {'id': 'a', 'date': '2026-11-20', 'startTime': '16:00', 'endTime': '00:00', 'status': 'CANCELLED'},
      ],
    });
    expect(row.onDate('2026-11-20'), isEmpty);
  });

  test('a leave request reads balance, clash and cover', () {
    final r = HrLeaveRequest.fromJson({
      'id': 'l1',
      'staff': {'id': 's1', 'name': 'Ravi', 'designation': 'Cashier'},
      'typeKey': 'sick',
      'fromDate': '2026-11-21',
      'toDate': '2026-11-21',
      'days': '1.0',
      'status': 'PENDING',
      'balanceAfter': 4,
      'clash': {'roleKey': 'bartender', 'remaining': 1, 'min': 2, 'date': '2026-11-30'},
      'cover': [
        {'id': 's9', 'name': 'Lena'},
      ],
    });
    expect(r.staff.name, 'Ravi');
    expect(r.days, 1.0);
    expect(r.balanceAfter, 4);
    expect(r.clash!.remaining, 1);
    expect(r.clash!.min, 2);
    expect(r.cover, ['Lena']);
    final plain = HrLeaveRequest.fromJson({'id': 'l2', 'staffId': 's2'});
    expect(plain.clash, isNull);
    expect(plain.cover, isEmpty);
    expect(plain.staff.id, 's2');
  });

  test('attendance flags come as a list or a map', () {
    final a = HrAttendanceDay.fromJson({
      'staffId': 's1',
      'date': '2026-11-14',
      'flags': ['missingClockOut', 'edited'],
      'events': [
        {'id': 'e1', 'type': 'CLOCK_IN', 'at': '2026-11-14T10:32:00.000Z'},
        {'id': 'e2', 'type': 'CLOCK_IN', 'at': '2026-11-14T10:40:00.000Z', 'voidedAt': '2026-11-14T11:00:00.000Z'},
      ],
    });
    expect(a.flags, {HrFlag.missingClockOut, HrFlag.edited});
    expect(a.events, hasLength(2));
    expect(a.liveEvents, hasLength(1));
    final b = HrAttendanceDay.fromJson({
      'staffId': 's1',
      'date': '2026-11-14',
      'flags': {'late': true, 'absent': false},
    });
    expect(b.flags, {HrFlag.late});
  });

  test('the config round-trips and always sends weekStartsOn 1', () {
    final json = {
      'roles': [
        {'key': 'bartender', 'name': 'Bartender', 'points': 1.2, 'minPerDay': 2},
      ],
      'leaveTypes': [
        {'key': 'casual', 'name': 'Casual', 'perYear': 8, 'paid': true},
      ],
      'leaveYearStartMonth': 4,
      'weekStartsOn': 1,
      'lateGraceMinutes': 5,
      'absentAfterMinutes': 15,
      'dailyOvertimeAfterHours': 9,
      'weeklyOvertimeAfterHours': 48,
      'tips': {'method': 'EQUAL', 'houseSharePercentOfService': 20, 'includeCashTips': false},
      'publishViaWhatsapp': false,
    };
    final c = HrConfig.fromJson(json);
    expect(c.roles.single.points, 1.2);
    expect(c.leaveYearStartMonth, 4);
    expect(c.tipsMethod, HrTipMethod.equal);
    expect(c.includeCashTips, isFalse);
    expect(c.role('bartender')!.minPerDay, 2);
    expect(c.role('x'), isNull);
    final out = c.toJson();
    expect(out['weekStartsOn'], 1);
    expect((out['tips'] as Map)['method'], 'EQUAL');
    expect(HrConfig.fromJson(out).toJson(), out);
  });

  test('a shift input sends template or custom times, and force only when set', () {
    const withTemplate = HrShiftInput(staffId: 's', date: '2026-11-20', templateId: 't', startTime: '09:00', endTime: '10:00');
    expect(withTemplate.toJson().containsKey('startTime'), isFalse);
    expect(withTemplate.toJson().containsKey('force'), isFalse);
    const custom = HrShiftInput(staffId: 's', date: '2026-11-20', startTime: '09:00', endTime: '10:00', breakMinutes: 15);
    expect(custom.toJson()['startTime'], '09:00');
    expect(custom.toJson()['breakMinutes'], 15);
    expect(custom.withForce().toJson()['force'], isTrue);
  });

  test('tip lines and pools read money as strings', () {
    final pool = HrTipPool.fromJson({
      'weekStart': '2026-11-16',
      'tips': 31200,
      'serviceCharge': '12540',
      'houseShare': '2508.00',
      'pool': '41232.00',
      'method': 'HOURS_X_POINTS',
      'status': 'LOCKED',
      'lines': [
        {'staffId': 's1', 'name': 'Meera', 'points': '1.20', 'hours': '46.00', 'share': '0.2163', 'amount': '8918.00', 'adjustment': '100'},
      ],
    });
    expect(pool.tips, '31200.00');
    expect(pool.serviceCharge, '12540.00');
    expect(pool.locked, isTrue);
    expect(pool.lines.single.points, 1.2);
    expect(pool.lines.single.adjustment, '100.00');
  });

  test('a payroll preview carries its blockers', () {
    final p = HrPayrollPreview.fromJson({
      'staffCount': 15,
      'hours': 2840,
      'overtime': 112.5,
      'tipsAndService': '196400',
      'blockers': [
        {'staffId': 's1', 'name': 'Arun', 'date': '2026-11-14', 'kind': 'MISSING_CLOCK_OUT'},
      ],
    });
    expect(p.staffCount, 15);
    expect(p.overtime, 112.5);
    expect(p.tipsAndService, '196400.00');
    expect(p.blockers.single.name, 'Arun');
  });
}
