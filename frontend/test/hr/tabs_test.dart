import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/hr/data/hr_models.dart';
import 'package:pos_billing/features/hr/data/hr_providers.dart';
import 'package:pos_billing/features/hr/presentation/hr_l10n.dart';
import 'package:pos_billing/features/hr/presentation/hr_settings_screen.dart';
import 'package:pos_billing/features/hr/presentation/staff_screen.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import 'hr_test_helpers.dart';

const _wide = Size(1500, 1100);

Future<void> _open(WidgetTester tester, repo, HrTab tab, {List<HrFile>? saved}) async {
  useSurface(tester, _wide);
  await tester.pumpWidget(hrTestApp(repo: repo, saved: saved, child: StaffScreen(initialTab: tab)));
  await tester.pumpAndSettle();
}

void main() {
  group('attendance', () {
    testWidgets('today against the roster, with statuses', (tester) async {
      await _open(tester, demoHr(), HrTab.attendance);
      expect(find.text('On shift'), findsOneWidget);
      expect(find.text('Late 14 min'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-today-in-st-meera'))).data, '6:52 pm');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-today-sched-st-ravi'))).data, '4 pm');
    });

    testWidgets('mark leave for the absent cashier', (tester) async {
      await _open(tester, demoHr(), HrTab.attendance);
      await tapKey(tester, 'hr-today-leave-st-ravi');
      await tapKey(tester, 'hr-markleave-save');
      expect(find.text('Ravi marked on leave'), findsOneWidget);
      expect(find.text('On leave'), findsOneWidget);
    });

    testWidgets('find cover suggests Lena and assigns her', (tester) async {
      final repo = demoHr();
      await _open(tester, repo, HrTab.attendance);
      await tapKey(tester, 'hr-today-cover-st-ravi');
      expect(find.byKey(const ValueKey('hr-cover-row-st-lena')), findsOneWidget);
      await tapKey(tester, 'hr-cover-assign-st-lena');
      expect(find.text('Lena now covers the 4 pm shift'), findsOneWidget);
      final shift = await shiftOf(repo, 'st-lena', '2026-11-20');
      expect(shift.startTime, '16:00');
    });

    testWidgets('missing clock-outs are flagged and fixed with a reason', (tester) async {
      await _open(tester, demoHr(), HrTab.attendance);
      expect(find.byKey(const ValueKey('hr-flag-missingClockOut-st-arun-2026-11-14')), findsOneWidget);
      await tapKey(tester, 'hr-day-edit-st-arun-2026-11-14');
      await tapKey(tester, 'hr-events-add');
      await typeInto(tester, 'hr-event-time', '23:30');
      await tapKey(tester, 'hr-event-save');
      // A reason is required.
      expect(find.text('Enter a reason'), findsOneWidget);
      await typeInto(tester, 'hr-event-reason', 'Forgot to clock out');
      await tapKey(tester, 'hr-event-save');
      expect(find.text('Saved. The change is kept in the audit trail.'), findsOneWidget);
      await tapKey(tester, 'hr-events-close');
      expect(find.byKey(const ValueKey('hr-flag-missingClockOut-st-arun-2026-11-14')), findsNothing);
      expect(find.byKey(const ValueKey('hr-flag-edited-st-arun-2026-11-14')), findsOneWidget);
    });

    testWidgets('a bad range is refused', (tester) async {
      await _open(tester, demoHr(), HrTab.attendance);
      await typeInto(tester, 'hr-att-from', '2026-12-01');
      await tapKey(tester, 'hr-att-apply');
      expect(find.text('The start date is after the end date'), findsOneWidget);
    });
  });

  group('leave', () {
    testWidgets('requests show balance after, clash and cover', (tester) async {
      await _open(tester, demoHr(), HrTab.leave);
      expect(find.text('Match night · 1 bartender left'), findsOneWidget);
      expect(find.text('Cover found: Lena'), findsOneWidget);
      expect(find.text('No clash'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-leave-balance-lv-meera'))).data, '5');
    });

    testWidgets('approve anyway, decline, and approve with cancelled shifts offering cover', (tester) async {
      await _open(tester, demoHr(), HrTab.leave);
      await tapKey(tester, 'hr-leave-approve-lv-meera');
      expect(find.text('Leave approved for Meera'), findsOneWidget);
      await tapKey(tester, 'hr-leave-decline-lv-daniel');
      expect(find.text('Leave declined for Daniel'), findsOneWidget);
      await tapKey(tester, 'hr-leave-approve-lv-ravi');
      expect(find.text('1 shift was cancelled. Find cover for it?'), findsOneWidget);
      await tapKey(tester, 'hr-leave-done');
      expect(find.text('Leave requests · 0 waiting'), findsOneWidget);
    });

    testWidgets('balances with adjust, and swap approval', (tester) async {
      final repo = demoHr();
      await _open(tester, repo, HrTab.leave);
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-bal-st-meera-casual'))).data, '6 of 8');
      await tapKey(tester, 'hr-bal-adjust-st-meera');
      await typeInto(tester, 'hr-adjust-amount', '1');
      await tapKey(tester, 'hr-adjust-save');
      expect(find.text('Enter a reason'), findsOneWidget);
      await typeInto(tester, 'hr-adjust-reason', 'Carry over');
      await tapKey(tester, 'hr-adjust-save');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-bal-st-meera-casual'))).data, '7 of 9');

      expect(find.text('Meera offers Sun 22 Nov Evening to Lena'), findsOneWidget);
      await tapKey(tester, 'hr-swap-approve-sw-1');
      expect(find.byKey(const ValueKey('hr-swap-empty')), findsOneWidget);
      final sun = await shiftOf(repo, 'st-lena', '2026-11-22');
      expect(sun.templateName, 'Evening');
    });
  });

  group('templates', () {
    testWidgets('lists templates, stations and staff; adds a template and a station', (tester) async {
      final repo = demoHr();
      await _open(tester, repo, HrTab.templates);
      expect(find.text('4 pm–12 am (next day)'), findsOneWidget);
      expect(find.text('Main bar'), findsWidgets);
      expect(find.byKey(const ValueKey('hr-staff-row-st-meera')), findsOneWidget);

      await tapKey(tester, 'hr-tpl-add');
      await typeInto(tester, 'hr-tpl-name', 'Brunch');
      await typeInto(tester, 'hr-tpl-start', '10:00');
      await typeInto(tester, 'hr-tpl-end', '16:00');
      await tapKey(tester, 'hr-tpl-save');
      expect(find.text('Template saved'), findsOneWidget);
      expect(find.text('10 am–4 pm'), findsOneWidget);

      await typeInto(tester, 'hr-station-name', 'Patio');
      await tapKey(tester, 'hr-station-add');
      expect(find.text('Patio'), findsOneWidget);
    });

    testWidgets('adds a staff profile for a user without one', (tester) async {
      final repo = demoHr();
      await _open(tester, repo, HrTab.templates);
      await tapKey(tester, 'hr-staff-add');
      await pickOption<String>(tester, 'hr-staff-user', 'Sam Thomas');
      await pickOption<String>(tester, 'hr-staff-role', 'Waiter');
      await tapKey(tester, 'hr-staff-save');
      expect(find.text('Staff profile saved'), findsOneWidget);
      expect((await repo.staff()).any((p) => p.name == 'Sam Thomas'), isTrue);
    });
  });

  group('tips', () {
    testWidgets('pool breakdown, adjust a line with a reason, then lock', (tester) async {
      await _open(tester, demoHr(), HrTab.tips);
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-tips-pool'))).data, '₹41,232');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-tips-house'))).data, '₹2,508');
      expect(find.text('Not paid out yet'), findsOneWidget);
      expect(find.text('21.6%'), findsOneWidget);

      await tapKey(tester, 'hr-tips-adjust-st-meera');
      await typeInto(tester, 'hr-tipadj-amount', '100');
      await tapKey(tester, 'hr-tipadj-save');
      expect(find.text('Enter a reason'), findsOneWidget);
      await typeInto(tester, 'hr-tipadj-note', 'Covered a double');
      await tapKey(tester, 'hr-tipadj-save');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-tips-adjustment-st-meera'))).data, '+₹100');

      await tapKey(tester, 'hr-tips-lock');
      await tapKey(tester, 'hr-tips-lock-confirm');
      expect(find.text('Locked and added to payroll'), findsWidgets);
      expect(find.byKey(const ValueKey('hr-tips-lock')), findsNothing);
      expect(find.byKey(const ValueKey('hr-tips-adjust-st-meera')), findsNothing);
    });

    testWidgets('changing the split rule recomputes the lines', (tester) async {
      await _open(tester, demoHr(), HrTab.tips);
      await pickOption<String>(tester, 'hr-tips-method', 'Equal shares');
      expect(find.text('20.0%'), findsWidgets);
    });

    testWidgets('an unallocated week cannot be locked', (tester) async {
      await _open(tester, demoHr(), HrTab.tips);
      await tapKey(tester, 'hr-tips-next');
      await tapKey(tester, 'hr-tips-lock');
      await tapKey(tester, 'hr-tips-lock-confirm');
      expect(find.textContaining('Nobody has worked hours this week'), findsOneWidget);
    });
  });

  group('payroll', () {
    testWidgets('blocked until the missing clock-outs are fixed, then downloads', (tester) async {
      final repo = demoHr();
      final saved = <HrFile>[];
      await _open(tester, repo, HrTab.payroll, saved: saved);
      expect(
        find.text('2 staff have missing clock-outs (Arun 14 Nov, Lena 18 Nov). Fix them in Attendance before exporting.'),
        findsOneWidget,
      );
      expect(pressedOf(tester, 'hr-pay-export'), isNull);
      expect(find.textContaining('November 2026'), findsWidgets);

      await tapKey(tester, 'hr-pay-fix');
      expect(find.text('Today’s attendance'), findsOneWidget);
      await repo.addEvent(staffId: 'st-arun', type: HrEventType.clockOut, at: DateTime(2026, 11, 14, 23), reason: 'fix');
      await repo.addEvent(staffId: 'st-lena', type: HrEventType.clockOut, at: DateTime(2026, 11, 18, 23), reason: 'fix');
      await tapKey(tester, 'hr-tabbar-payroll');
      expect(find.byKey(const ValueKey('hr-pay-blockers')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-pay-staff'))).data, '15');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-pay-hours'))).data, '2,840 · 112');
      expect(tester.widget<Text>(find.byKey(const ValueKey('hr-pay-tips'))).data, '₹1,96,400');

      await tapKey(tester, 'hr-pay-export');
      expect(saved.single.filename, 'payroll-xlsx-2026-11-01-2026-11-30.xlsx');
      await pickOption<String>(tester, 'hr-pay-format', 'Zoho Payroll');
      await tapKey(tester, 'hr-pay-export');
      expect(saved.last.filename, 'payroll-zoho-2026-11-01-2026-11-30.csv');
      expect(find.text('Exported payroll-zoho-2026-11-01-2026-11-30.csv'), findsOneWidget);
    });
  });

  group('settings', () {
    testWidgets('shows the config and saves a changed house share', (tester) async {
      useSurface(tester, const Size(1000, 2400));
      final repo = demoHr();
      await tester.pumpWidget(hrTestApp(repo: repo, child: const HrSettingsScreen()));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fieldIn('hr-set-role-name-0')).controller!.text, 'Bartender');
      expect(tester.widget<TextField>(fieldIn('hr-set-role-points-0')).controller!.text, '1.2');
      await typeInto(tester, 'hr-set-house', '25');
      await tapKey(tester, 'hr-set-save');
      expect(find.text('HR settings saved'), findsOneWidget);
      expect((await repo.config()).houseSharePercentOfService, 25);
    });

    testWidgets('an invalid number blocks the save; new roles get a key from the name', (tester) async {
      useSurface(tester, const Size(1000, 2400));
      final repo = demoHr();
      await tester.pumpWidget(hrTestApp(repo: repo, child: const HrSettingsScreen()));
      await tester.pumpAndSettle();
      await typeInto(tester, 'hr-set-late', 'x');
      await tapKey(tester, 'hr-set-save');
      expect(find.text('Fix the highlighted fields first.'), findsOneWidget);
      await typeInto(tester, 'hr-set-late', '7');
      await tapKey(tester, 'hr-set-role-add');
      await typeInto(tester, 'hr-set-role-name-6', 'Sous chef');
      await tapKey(tester, 'hr-set-save');
      final c = await repo.config();
      expect(c.lateGraceMinutes, 7);
      expect(c.roles.last.key, 'sous_chef');
    });
  });

  group('error mapping', () {
    testWidgets('known codes get friendly messages, unknown ones fall back', (tester) async {
      late AppLocalizations l;
      await tester.pumpWidget(hrTestApp(
        repo: demoHr(),
        child: Builder(builder: (c) {
          l = AppLocalizations.of(c);
          return const SizedBox();
        }),
      ));
      String m(String code, [int status = 409]) => hrErrorMessage(l, ApiError(status: status, code: code, message: 'raw'));
      expect(m('SHIFT_OVERLAP'), l.hr_err_shift_overlap);
      expect(m('ON_LEAVE'), l.hr_err_on_leave);
      expect(m('OVER_WEEKLY_HOURS'), l.hr_err_over_weekly_hours);
      expect(m('TIP_POOL_UNALLOCATED'), l.hr_err_tip_unallocated);
      expect(m('TIP_POOL_LOCKED'), l.hr_err_tip_locked);
      expect(m('TIP_POOL_EMPTY'), l.hr_err_tip_empty);
      expect(m('ADJUSTMENT_TOO_LOW'), l.hr_err_adjustment_too_low);
      expect(m('PAYROLL_BLOCKED'), l.hr_err_payroll_blocked);
      expect(m('PIN_AMBIGUOUS'), l.hr_err_pin_ambiguous);
      expect(m('SOMETHING_NEW'), 'raw');
      expect(m('SOMETHING_NEW', 403), l.hr_err_forbidden);
      expect(hrErrorMessage(l, const ApiError(status: 0, message: 'x')), l.hr_err_network);
      expect(hrErrorMessage(l, StateError('bug')), l.hr_err_generic);
    });
  });
}
