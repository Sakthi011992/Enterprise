import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/hr/data/hr_providers.dart';
import 'package:pos_billing/features/hr/data/mock_hr_repository.dart';
import 'package:pos_billing/features/hr/presentation/staff_screen.dart';

import 'hr_test_helpers.dart';

const _wide = Size(1500, 1100);
const _phone = Size(420, 900);

Future<MockHrRepository> _open(WidgetTester tester, {Size size = _wide, Session? session}) async {
  useSurface(tester, size);
  final repo = demoHr();
  await tester.pumpWidget(hrTestApp(repo: repo, session: session, child: const StaffScreen()));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('the week grid shows staff, role-coloured shift blocks, hours, labour cost and the published state', (tester) async {
    await _open(tester);

    expect(find.text('16–22 Nov'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-roster-cards')), findsNothing);
    expect(find.text('Meera'), findsOneWidget);
    expect(find.text('Bartender'), findsOneWidget);
    expect(find.text('Ravi'), findsOneWidget);
    // Evening (4 pm–12 am) and Late (7 pm–2 am) blocks show short times.
    expect(find.text('4–12'), findsWidgets);
    expect(find.text('7–2'), findsWidgets);
    // Role legend, the week's labour cost and the labour row under the days.
    expect(find.byKey(const ValueKey('hr-role-legend')), findsOneWidget);
    expect(find.text('Labour cost 18.2% of sales'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-labour-row')), findsOneWidget);
    // Hours: Meera has 3 Evening (7.5 h) and 3 Late (6.5 h) shifts.
    expect(tester.widget<Text>(find.byKey(const ValueKey('hr-hours-st-meera'))).data, '42');
    expect(tester.widget<Text>(find.byKey(const ValueKey('hr-hours-st-daniel'))).data, '45');
    expect(find.text('Published'), findsOneWidget);
    // Off cells are there for the days without a shift.
    expect(find.byKey(const ValueKey('hr-off-st-meera-2026-11-16')), findsOneWidget);
  });

  testWidgets('a pill opens the drawer: edit the break and the note, save, and the week becomes a draft', (tester) async {
    final repo = await _open(tester);
    final fri = await shiftOf(repo, 'st-meera', '2026-11-20');

    await tapKey(tester, 'hr-pill-${fri.id}');
    expect(find.text('Edit shift'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-delete')), findsOneWidget);

    await pickOption<int>(tester, 'hr-shift-break', '60 min');
    await typeInto(tester, 'hr-shift-note', 'Match night');
    await tapKey(tester, 'hr-shift-save');

    expect(repo.lastShiftInput!.breakMinutes, 60);
    expect(repo.lastShiftInput!.note, 'Match night');
    expect(repo.lastShiftInput!.templateId, 'tpl-late');
    expect(find.text('Shift saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-save')), findsNothing);
    // The edited pill went back to draft, so the week reads "Draft changes".
    expect(find.text('Draft changes'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('hr-hours-st-meera'))).data, '41.5');
  });

  testWidgets('an overlapping shift is refused with a clear message', (tester) async {
    final repo = await _open(tester);

    await tapKey(tester, 'hr-add-shift');
    expect(find.text('Add shift'), findsWidgets);
    await pickOption<String>(tester, 'hr-shift-staff', 'Meera');
    await pickOption<String>(tester, 'hr-shift-template', 'Custom times');
    await typeInto(tester, 'hr-shift-start', '20:00');
    await typeInto(tester, 'hr-shift-end', '23:00');
    await tapKey(tester, 'hr-shift-save');

    expect(find.text('This overlaps another shift for the same person.'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-force')), findsNothing);
    expect(repo.lastShiftInput!.date, '2026-11-20');
    // The drawer stays open so the manager can fix it.
    expect(find.byKey(const ValueKey('hr-shift-save')), findsOneWidget);
  });

  testWidgets('a shift on approved leave is refused', (tester) async {
    await _open(tester);

    await tapKey(tester, 'hr-off-st-ravi-2026-11-16');
    expect(find.text('Add shift'), findsWidgets);
    await tapKey(tester, 'hr-shift-save');

    expect(find.text('This person is on approved leave that day.'), findsOneWidget);
  });

  testWidgets('over the weekly hours: refused, then "Save anyway" forces it', (tester) async {
    final repo = await _open(tester);

    await tapKey(tester, 'hr-off-st-daniel-2026-11-19');
    await tapKey(tester, 'hr-shift-save');
    expect(find.text('This takes the person over their weekly hours limit.'), findsOneWidget);
    expect(repo.lastShiftInput!.force, isFalse);

    await tapKey(tester, 'hr-shift-force');
    expect(repo.lastShiftInput!.force, isTrue);
    expect(find.text('Shift saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-save')), findsNothing);
    // Over the limit: the hours show as 52.5.
    expect(tester.widget<Text>(find.byKey(const ValueKey('hr-hours-st-daniel'))).data, '52.5');
  });

  testWidgets('a custom shift needs valid times', (tester) async {
    final repo = await _open(tester);
    await tapKey(tester, 'hr-add-shift');
    await pickOption<String>(tester, 'hr-shift-staff', 'Lena');
    await pickOption<String>(tester, 'hr-shift-template', 'Custom times');
    await typeInto(tester, 'hr-shift-start', '25:00');
    await tapKey(tester, 'hr-shift-save');
    expect(find.text('Enter a time as HH:mm'), findsWidgets);
    expect(repo.lastShiftInput, isNull);

    await typeInto(tester, 'hr-shift-start', '10:00');
    await typeInto(tester, 'hr-shift-end', '14:00');
    await tapKey(tester, 'hr-shift-save');
    expect(repo.lastShiftInput!.startTime, '10:00');
    expect(repo.lastShiftInput!.endTime, '14:00');
    expect(repo.lastShiftInput!.templateId, isNull);
    expect(find.text('Shift saved'), findsOneWidget);
  });

  testWidgets('delete asks first, then cancels the shift', (tester) async {
    final repo = await _open(tester);
    final sat = await shiftOf(repo, 'st-meera', '2026-11-21');

    await tapKey(tester, 'hr-pill-${sat.id}');
    await tapKey(tester, 'hr-shift-delete');
    expect(find.text('Delete this shift?'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Shift deleted'), findsOneWidget);
    expect(find.byKey(ValueKey('hr-pill-${sat.id}')), findsNothing);
    expect(find.byKey(const ValueKey('hr-off-st-meera-2026-11-21')), findsOneWidget);
  });

  testWidgets('on a phone it is one day at a time and the drawer is a sheet', (tester) async {
    await _open(tester, size: _phone);

    expect(find.byKey(const ValueKey('hr-roster-cards')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsNothing);
    expect(find.byKey(const ValueKey('hr-card-st-meera')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-card-st-ravi')), findsOneWidget);

    await tapKey(tester, 'hr-day-2026-11-17');
    await tapKey(tester, 'hr-off-st-lena-2026-11-17');
    expect(find.byKey(const ValueKey('hr-shift-editor')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-save')), findsOneWidget);
    await tapKey(tester, 'hr-shift-cancel');
    expect(find.byKey(const ValueKey('hr-shift-editor')), findsNothing);
  });

  testWidgets('a view-only user sees the roster but no actions', (tester) async {
    await _open(tester, session: hrSession(permissions: hrViewOnly()));

    expect(find.byKey(const ValueKey('hr-roster-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-add-shift')), findsNothing);
    expect(find.byKey(const ValueKey('hr-copy-week')), findsNothing);
    expect(find.byKey(const ValueKey('hr-publish')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('hr-off-st-ravi-2026-11-16')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hr-shift-save')), findsNothing);
  });

  testWidgets('week arrows move the roster; an empty week has no status and no forecast', (tester) async {
    await _open(tester);
    await tapKey(tester, 'hr-week-next');
    expect(find.text('23–29 Nov'), findsOneWidget);
    expect(find.text('No shifts yet'), findsOneWidget);
    expect(find.text('Labour cost: no sales forecast yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-week-today')), findsOneWidget);
    await tapKey(tester, 'hr-week-today');
    expect(find.text('16–22 Nov'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-week-today')), findsNothing);
  });

  test('tab from query', () {
    expect(StaffScreen.tabFromQuery('attendance'), HrTab.attendance);
    expect(StaffScreen.tabFromQuery('payroll'), HrTab.payroll);
    expect(StaffScreen.tabFromQuery('x'), isNull);
    expect(StaffScreen.tabFromQuery(null), isNull);
  });
}
