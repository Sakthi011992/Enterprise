import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/hr/data/hr_models.dart';
import 'package:pos_billing/features/hr/domain/hr_rules.dart';

void main() {
  test('weeks start on Monday and span seven dates', () {
    expect(mondayOfWire(DateTime(2026, 11, 20)), '2026-11-16');
    expect(mondayOfWire(DateTime(2026, 11, 22)), '2026-11-16');
    expect(mondayOfWire(DateTime(2026, 11, 23)), '2026-11-23');
    expect(addDaysWire('2026-11-30', 1), '2026-12-01');
    expect(addDaysWire('2026-01-01', -1), '2025-12-31');
    expect(previousWeek('2026-11-16'), '2026-11-09');
    expect(weekDatesOf('2026-11-16'), [
      '2026-11-16', '2026-11-17', '2026-11-18', '2026-11-19', '2026-11-20', '2026-11-21', '2026-11-22',
    ]);
  });

  test('labels read like the board', () {
    expect(weekRangeLabel('2026-11-16'), '16–22 Nov');
    expect(weekRangeLabel('2026-11-30'), '30 Nov – 6 Dec');
    expect(hrDayTitle('2026-11-21'), 'Sat 21 Nov');
    expect(hrDateRange('2026-12-07', '2026-12-11'), '7–11 Dec');
    expect(hrDateRange('2026-11-30', '2026-12-02'), '30 Nov – 2 Dec');
    expect(hrDateRange('2026-11-21', '2026-11-21'), '21 Nov');
    expect(timeLabel('19:00'), '7 pm');
    expect(timeLabel('00:00'), '12 am');
    expect(timeLabel('16:30'), '4:30 pm');
    expect(timeRangeLabel('16:00', '00:00'), '4 pm–12 am');
    expect(clockLabel(DateTime(2026, 11, 20, 18, 52)), '6:52 pm');
    expect(periodLabel('2026-11-01', '2026-11-30'), 'November 2026');
    expect(periodLabel('2026-11-01', '2026-11-15'), '1–15 Nov');
  });

  test('times: parsing, overnight and shift minutes', () {
    expect(parseHhmm('19:00'), 1140);
    expect(parseHhmm('7:05'), 425);
    expect(parseHhmm('24:00'), isNull);
    expect(parseHhmm('19'), isNull);
    expect(normaliseHhmm('7:05'), '07:05');
    expect(isOvernight('19:00', '02:00'), isTrue);
    expect(isOvernight('16:00', '00:00'), isTrue);
    expect(isOvernight('09:00', '17:00'), isFalse);
    expect(shiftMinutes('16:00', '00:00', 30), 450);
    expect(shiftMinutes('19:00', '02:00', 30), 390);
    expect(shiftMinutes('09:00', '10:00', 90), 0);
    expect(durationLabel(433), '7 h 13 m');
    expect(durationLabel(120), '2 h');
    expect(durationLabel(45), '45 m');
    expect(minutesAsHours(2760), '46');
    expect(minutesAsHours(2730), '45.5');
  });

  test('date ranges are validated', () {
    expect(hrRangeProblem('2026-11-01', '2026-11-30'), isNull);
    expect(hrRangeProblem('2026-11-30', '2026-11-01'), 'order');
    expect(hrRangeProblem('2026-13-01', '2026-11-01'), 'invalid');
    expect(hrRangeProblem('x', '2026-11-01'), 'invalid');
    expect(hrRangeProblem('2026-02-30', '2026-03-01'), 'invalid');
  });

  test('keys from names and number text', () {
    expect(keyFromName(' Sous Chef '), 'sous_chef');
    expect(keyFromName('Front-of-house'), 'front_of_house');
    expect(plainNumber(1.2), '1.2');
    expect(plainNumber(1), '1');
  });

  test('attendance tones group the statuses', () {
    expect(attendanceTone(HrAttStatus.onShift), HrTone.ok);
    expect(attendanceTone(HrAttStatus.late), HrTone.warn);
    expect(attendanceTone(HrAttStatus.absent), HrTone.bad);
    expect(attendanceTone(HrAttStatus.missingClockOut), HrTone.bad);
    expect(attendanceTone(HrAttStatus.scheduled), HrTone.neutral);
  });

  test('who gets a WhatsApp on publish: consent, a number and a shift this week', () {
    const meera = HrStaffProfile(id: 'a', userId: 'u1', name: 'Meera', phone: '+91 98', roleKey: 'bartender', whatsappConsent: true);
    const daniel = HrStaffProfile(id: 'b', userId: 'u2', name: 'Daniel', phone: '+91 97', roleKey: 'chef');
    const noPhone = HrStaffProfile(id: 'c', userId: 'u3', name: 'Ravi', roleKey: 'cashier', whatsappConsent: true);
    const idle = HrStaffProfile(id: 'd', userId: 'u4', name: 'Lena', phone: '+91 96', roleKey: 'cashier', whatsappConsent: true);
    HrShift shift(HrStaffProfile p) =>
        HrShift(id: 's-${p.id}', staff: p.ref, date: '2026-11-16', startTime: '16:00', endTime: '00:00');
    final roster = HrRoster(weekStart: '2026-11-16', staff: [
      for (final p in [meera, daniel, noPhone]) HrRosterRow(staff: p.ref, shifts: [shift(p)]),
      HrRosterRow(staff: idle.ref, shifts: const []),
    ]);
    expect([for (final p in notifiable([meera, daniel, noPhone, idle], roster)) p.name], ['Meera']);
  });
}
