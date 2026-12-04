import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/hr/data/hr_providers.dart';
import 'package:pos_billing/features/hr/presentation/staff_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'hr_test_helpers.dart';

const _wide = Size(1500, 1100);

void main() {
  testWidgets('the six tabs follow the board and each shows its own body', (tester) async {
    useSurface(tester, _wide);
    await tester.pumpWidget(hrTestApp(repo: demoHr(), child: const StaffScreen()));
    await tester.pumpAndSettle();

    for (final t in ['roster', 'attendance', 'leave', 'templates', 'tips', 'payroll']) {
      expect(find.byKey(ValueKey('hr-tabbar-$t')), findsOneWidget, reason: t);
    }
    expect(find.text('Staff & shifts'), findsWidgets);
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsOneWidget);

    await tapKey(tester, 'hr-tabbar-attendance');
    expect(find.text('Today’s attendance'), findsOneWidget);
    await tapKey(tester, 'hr-tabbar-leave');
    expect(find.text('Leave requests · 3 waiting'), findsOneWidget);
    await tapKey(tester, 'hr-tabbar-templates');
    expect(find.text('Stations'), findsOneWidget);
    await tapKey(tester, 'hr-tabbar-tips');
    expect(find.byKey(const ValueKey('hr-tips-pool')), findsOneWidget);
    await tapKey(tester, 'hr-tabbar-payroll');
    expect(find.byKey(const ValueKey('hr-pay-export')), findsOneWidget);
  });

  testWidgets('?tab= opens that tab first', (tester) async {
    useSurface(tester, _wide);
    await tester.pumpWidget(hrTestApp(repo: demoHr(), child: const StaffScreen(initialTab: HrTab.attendance)));
    await tester.pumpAndSettle();
    expect(find.text('Today’s attendance'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsNothing);
  });

  testWidgets('only the tabs a user may see are listed', (tester) async {
    useSurface(tester, _wide);
    await tester.pumpWidget(hrTestApp(
      repo: demoHr(),
      session: hrSession(permissions: {Perm.hrTips: grant(AccessLevel.view)}),
      child: const StaffScreen(initialTab: HrTab.payroll),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('hr-tabbar-tips')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-tabbar-roster')), findsNothing);
    expect(find.byKey(const ValueKey('hr-tabbar-payroll')), findsNothing);
    // Payroll was asked for but is not allowed: the first allowed tab opens.
    expect(find.byKey(const ValueKey('hr-tips-pool')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-add-shift')), findsNothing);
  });

  testWidgets('no hr keys at all shows the no-access page', (tester) async {
    useSurface(tester, _wide);
    await tester.pumpWidget(hrTestApp(
      repo: demoHr(),
      session: hrSession(permissions: {Perm.adminUsers: grant(AccessLevel.view)}),
      child: const StaffScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('You can’t see staff and shifts on this device.'), findsOneWidget);
  });

  testWidgets('Copy last week copies into the shown week and lists what it skipped', (tester) async {
    useSurface(tester, _wide);
    final repo = demoHr();
    await tester.pumpWidget(hrTestApp(repo: repo, child: const StaffScreen()));
    await tester.pumpAndSettle();

    // Next week is empty; copying "last week" (the shown one) fills it.
    await tapKey(tester, 'hr-week-next');
    await tapKey(tester, 'hr-copy-week');

    expect(find.byKey(const ValueKey('hr-copy-created')), findsOneWidget);
    expect(find.text('29 shifts copied as drafts.'), findsOneWidget);
    // Ravi has approved leave on Tue 24 Nov.
    expect(find.text('1 shift was skipped:'), findsOneWidget);
    expect(find.text('Ravi · Tue 24 Nov · on approved leave'), findsOneWidget);

    await tapKey(tester, 'hr-copy-close');
    expect(find.text('Draft changes'), findsOneWidget);
    expect(find.text('Week of 23–29 Nov'), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsOneWidget);
  });

  testWidgets('Publish names who is notified, then publishes the drafts', (tester) async {
    useSurface(tester, _wide);
    final repo = demoHr();
    await tester.pumpWidget(hrTestApp(repo: repo, child: const StaffScreen()));
    await tester.pumpAndSettle();

    // Edit one shift so there is something to publish.
    final fri = await shiftOf(repo, 'st-meera', '2026-11-20');
    await tapKey(tester, 'hr-pill-${fri.id}');
    await tapKey(tester, 'hr-shift-save');
    expect(find.text('Draft changes'), findsOneWidget);

    await tapKey(tester, 'hr-publish');
    expect(find.text('Publish the week of 16–22 Nov?'), findsOneWidget);
    // Daniel has no WhatsApp consent, so he sees the roster in the app only.
    expect(
      find.text('4 people get their week on WhatsApp and in the app: Meera, Arun, Priya, Ravi.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('hr-publish-app-only')), findsOneWidget);

    await tapKey(tester, 'hr-publish-confirm');
    expect(find.text('Published 1 shifts · 1 notified'), findsOneWidget);
    expect(find.text('Published'), findsOneWidget);
    expect(find.text('Draft changes'), findsNothing);
  });

  testWidgets('cancelling the publish dialog changes nothing', (tester) async {
    useSurface(tester, _wide);
    final repo = demoHr();
    await tester.pumpWidget(hrTestApp(repo: repo, child: const StaffScreen()));
    await tester.pumpAndSettle();

    await tapKey(tester, 'hr-publish');
    await tapKey(tester, 'hr-publish-cancel');
    expect(find.byKey(const ValueKey('hr-publish-confirm')), findsNothing);
    expect(find.textContaining('Published '), findsNothing);
  });

  testWidgets('the header actions work from another tab too (Add shift jumps to the roster)', (tester) async {
    useSurface(tester, _wide);
    await tester.pumpWidget(hrTestApp(repo: demoHr(), child: const StaffScreen(initialTab: HrTab.leave)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsNothing);

    await tapKey(tester, 'hr-add-shift');
    expect(find.byKey(const ValueKey('hr-roster-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-shift-save')), findsOneWidget);
  });
}
