import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/hr/data/my_hr_repository.dart';
import 'package:pos_billing/features/hr/presentation/me/my_shifts_screen.dart';

import 'hr_me_test_helpers.dart';

Future<void> pumpScreen(WidgetTester tester, MockMyHrRepository repo, {Size size = const Size(420, 2200)}) async {
  useHrSurface(tester, size);
  await tester.pumpWidget(hrMeTestApp(repo: repo, child: const MyShiftsScreen()));
  await tester.pumpAndSettle();
}

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

void main() {
  group('states from the board fixture', () {
    testWidgets('today card shows Meera on shift, clocked in on time', (tester) async {
      await pumpScreen(tester, demoMyHr());
      expect(textOf(tester, 'hr-me-greeting'), 'Hi Meera');
      expect(find.text('Today · Main bar'), findsOneWidget);
      expect(textOf(tester, 'hr-me-today-range'), '7:00 pm – 2:00 am');
      expect(textOf(tester, 'hr-me-today-status'), 'Clocked in 6:52 pm · on time');
    });

    testWidgets('next shifts: Late, a swap badge, and Off days', (tester) async {
      await pumpScreen(tester, demoMyHr());
      expect(find.text('Sat 21 · Late'), findsOneWidget);
      expect(find.text('Sun 22 · Evening'), findsOneWidget);
      expect(find.text('7 pm – 2 am'), findsOneWidget);
      expect(find.text('4 pm – 12 am'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-badge-sh-sun')), findsOneWidget);
      expect(find.text('Swap requested'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-badge-sh-sat')), findsNothing);
      // Mon 23 has no shift.
      expect(find.descendant(of: find.byKey(const ValueKey('hr-me-day-2026-11-23')), matching: find.text('Mon 23')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('hr-me-day-2026-11-23')), matching: find.text('Off')),
          findsOneWidget);
    });

    testWidgets('tips this week and the leave balance', (tester) async {
      await pumpScreen(tester, demoMyHr());
      expect(textOf(tester, 'hr-me-tips-amount'), '₹3,420');
      expect(find.text('Casual · 6 days'), findsOneWidget);
      expect(find.text('Sick · 6 days'), findsOneWidget);
    });

    testWidgets('a user without a staff profile gets an explanation', (tester) async {
      await pumpScreen(tester, demoMyHr(hasProfile: false));
      expect(find.byKey(const ValueKey('hr-me-no-profile')), findsOneWidget);
      expect(find.text('No staff profile'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-request-leave')), findsNothing);
    });

    testWidgets('a server failure shows a retry and recovers', (tester) async {
      final repo = demoMyHr()..failNext = const ApiError(status: 500, message: 'Boom');
      await pumpScreen(tester, repo);
      expect(find.byKey(const ValueKey('hr-me-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('hr-me-greeting')), findsOneWidget);
    });

    testWidgets('works on a desktop width too', (tester) async {
      await pumpScreen(tester, demoMyHr(), size: const Size(1280, 1400));
      expect(textOf(tester, 'hr-me-greeting'), 'Hi Meera');
      expect(find.byKey(const ValueKey('hr-me-request-leave')), findsOneWidget);
    });
  });

  group('incoming swap offers', () {
    testWidgets('Arun\'s offer can be accepted', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      expect(find.text('Arun offers Tue 24 · Evening 4 pm – 12 am'), findsOneWidget);
      expect(find.text('“Family function”'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-accept-sw-in')));
      expect(repo.lastAcceptedSwap, 'sw-in');
      expect(find.byKey(const ValueKey('hr-me-incoming')), findsNothing);
      expect(find.text('Accepted. Your manager approves the swap next.'), findsOneWidget);
    });

    testWidgets('and declined', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-decline-sw-in')));
      expect(repo.lastDeclinedSwap, 'sw-in');
      expect(find.byKey(const ValueKey('hr-me-incoming')), findsNothing);
      expect(find.text('Offer declined'), findsOneWidget);
    });

    testWidgets('no offers, no card', (tester) async {
      await pumpScreen(tester, demoMyHr(withIncomingOffer: false));
      expect(find.byKey(const ValueKey('hr-me-incoming')), findsNothing);
    });
  });

  group('request leave', () {
    Future<void> openSheet(WidgetTester tester) => tapVisible(tester, find.byKey(const ValueKey('hr-me-request-leave')));

    testWidgets('empty form shows what is missing and sends nothing', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(find.text('Pick a leave type'), findsOneWidget);
      expect(find.text('Enter the first day'), findsOneWidget);
      expect(repo.lastLeave, isNull);
    });

    testWidgets('a good request is sent, then can be cancelled from the page', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await chooseOption(tester, 'hr-me-leave-type', 'Casual');
      expect(find.text('Balance: 6 days'), findsOneWidget);
      await typeInto(tester, fieldIn('hr-me-leave-from'), '2026-11-30');
      expect(find.text('This request: 1 day · 5 days left'), findsOneWidget);
      await typeInto(tester, fieldIn('hr-me-leave-reason'), 'Family function');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));

      final sent = repo.lastLeave!;
      expect(sent.typeKey, 'casual');
      expect(sent.fromDate, '2026-11-30');
      expect(sent.toDate, '2026-11-30');
      expect(sent.halfDay, isFalse);
      expect(sent.reason, 'Family function');
      expect(find.text('Leave request sent'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-leave-submit')), findsNothing);
      expect(find.byKey(const ValueKey('hr-me-pending-lv-100')), findsOneWidget);

      await tapVisible(tester, find.byKey(const ValueKey('hr-me-cancel-lv-100')));
      expect(repo.lastCancelledLeave, 'lv-100');
      expect(find.byKey(const ValueKey('hr-me-pending-lv-100')), findsNothing);
    });

    testWidgets('a half day sends halfDay and counts 0.5', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await chooseOption(tester, 'hr-me-leave-type', 'Sick');
      await typeInto(tester, fieldIn('hr-me-leave-from'), '2026-12-01');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-half')));
      expect(find.text('This request: 0.5 days · 5.5 days left'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(repo.lastLeave?.halfDay, isTrue);
      expect(repo.lastLeave?.typeKey, 'sick');
    });

    testWidgets('more days than the balance is refused before sending', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await chooseOption(tester, 'hr-me-leave-type', 'Casual');
      await typeInto(tester, fieldIn('hr-me-leave-from'), '2026-11-30');
      await typeInto(tester, fieldIn('hr-me-leave-to'), '2026-12-10');
      expect(find.byKey(const ValueKey('hr-me-leave-balance-error')), findsOneWidget);
      expect(find.text('Not enough balance. You have 6 days.'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(repo.lastLeave, isNull);
    });

    testWidgets('a last day before the first day is flagged', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await chooseOption(tester, 'hr-me-leave-type', 'Casual');
      await typeInto(tester, fieldIn('hr-me-leave-from'), '2026-12-02');
      await typeInto(tester, fieldIn('hr-me-leave-to'), '2026-12-01');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(find.text('The last day is before the first day'), findsOneWidget);
      expect(repo.lastLeave, isNull);
    });

    testWidgets('server answers INSUFFICIENT_BALANCE and LEAVE_OVERLAP show friendly lines', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await chooseOption(tester, 'hr-me-leave-type', 'Casual');
      await typeInto(tester, fieldIn('hr-me-leave-from'), '2026-11-30');

      repo.failNext = const ApiError(status: 409, code: 'INSUFFICIENT_BALANCE', message: 'raw');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(find.text('Not enough leave balance for this request.'), findsOneWidget);

      repo.failNext = const ApiError(status: 409, code: 'LEAVE_OVERLAP', message: 'raw');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-leave-submit')));
      expect(find.text('You already have leave on some of these days.'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-leave-submit')), findsOneWidget);
    });
  });

  group('swap a shift', () {
    Future<void> openSheet(WidgetTester tester) => tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-shift')));

    testWidgets('asks for a shift and a colleague first', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-submit')));
      expect(find.text('Choose a shift'), findsOneWidget);
      expect(find.text('Choose a colleague'), findsOneWidget);
      expect(repo.lastSwap, isNull);
    });

    testWidgets('offers Sat Late to Priya with a note, and the shift gets a badge', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      // Sun already has an open swap, so only Sat can be offered.
      expect(find.byKey(const ValueKey('hr-me-swap-shift-sh-sun')), findsNothing);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-shift-sh-sat')));
      await chooseOption(tester, 'hr-me-swap-colleague', 'Priya');
      await typeInto(tester, fieldIn('hr-me-swap-note'), 'Doctor visit');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-submit')));

      final sent = repo.lastSwap!;
      expect(sent.shiftId, 'sh-sat');
      expect(sent.toStaffId, 'sp-priya');
      expect(sent.note, 'Doctor visit');
      expect(find.text('Offer sent to Priya'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-badge-sh-sat')), findsOneWidget);
    });

    testWidgets('a server refusal stays in the sheet', (tester) async {
      final repo = demoMyHr();
      await pumpScreen(tester, repo);
      await openSheet(tester);
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-shift-sh-sat')));
      await chooseOption(tester, 'hr-me-swap-colleague', 'Ravi');
      repo.failNext = const ApiError(status: 409, code: 'SWAP_NOT_ALLOWED', message: 'Ravi is on leave that day');
      await tapVisible(tester, find.byKey(const ValueKey('hr-me-swap-submit')));
      expect(find.text('Ravi is on leave that day'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-me-swap-submit')), findsOneWidget);
    });
  });

  testWidgets('the Clock in / out button opens the clock dialog for Meera', (tester) async {
    await pumpScreen(tester, demoMyHr());
    await tapVisible(tester, find.byKey(const ValueKey('hr-me-clock')));
    expect(find.byKey(const ValueKey('hr-clock-act-BREAK_START')), findsOneWidget);
    expect(find.byKey(const ValueKey('hr-clock-act-OUT')), findsOneWidget);
  });
}
