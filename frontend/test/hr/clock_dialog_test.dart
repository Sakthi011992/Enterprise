import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/hr/data/my_hr_repository.dart';
import 'package:pos_billing/features/hr/presentation/clock/clock_dialog.dart';

import 'hr_me_test_helpers.dart';

Future<void> pumpHost(WidgetTester tester, MockMyHrRepository repo, {List<ClockResult?>? results}) async {
  useHrSurface(tester, const Size(900, 1400));
  await tester.pumpWidget(hrMeTestApp(
    repo: repo,
    child: Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () async {
            // Not `results?.add(await ...)`: that skips the await when results is null.
            final result = await showClockDialog(context);
            results?.add(result);
          },
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> enterPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.text(digit));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> otherMode(WidgetTester tester) => tapVisible(tester, find.byKey(const ValueKey('hr-clock-mode-other')));

Future<void> pick(WidgetTester tester, String action) =>
    tapVisible(tester, find.byKey(ValueKey('hr-clock-pick-$action')));

void main() {
  group('for yourself', () {
    testWidgets('actions follow the state: clocked in offers break and clock out', (tester) async {
      await pumpHost(tester, demoMyHr());
      expect(find.text('Clocked in since 6:52 pm'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-BREAK_START')), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-OUT')), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-IN')), findsNothing);
      expect(find.byKey(const ValueKey('hr-clock-act-BREAK_END')), findsNothing);
      // No PIN pad when acting for yourself.
      expect(find.byKey(const ValueKey('hr-clock-pin')), findsNothing);
    });

    testWidgets('start break sends no PIN and the toast says so', (tester) async {
      final repo = demoMyHr();
      final results = <ClockResult?>[];
      await pumpHost(tester, repo, results: results);
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-act-BREAK_START')));
      expect(repo.lastClock?.action, ClockAction.breakStart);
      expect(repo.lastClock?.pin, isNull);
      expect(results.single?.action, ClockAction.breakStart);
      expect(find.text('Meera is on a break'), findsOneWidget);
    });

    testWidgets('after a break the next action is End break, then Clock out shows worked time', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-act-BREAK_START')));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('You are on a break'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-BREAK_END')), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-OUT')), findsNothing);
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-act-BREAK_END')));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-act-OUT')));
      expect(find.text('Meera clocked out · Worked 22 m'), findsOneWidget);

      // Clocked out: only Clock in is left.
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text("You're not clocked in"), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-act-IN')), findsOneWidget);
    });

    testWidgets('close leaves without recording anything', (tester) async {
      final repo = demoMyHr();
      final results = <ClockResult?>[];
      await pumpHost(tester, repo, results: results);
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-close')));
      expect(results, [null]);
      expect(repo.lastClock, isNull);
    });
  });

  group('someone else by PIN (shared POS device)', () {
    testWidgets('Arun clocking in at 7:14 pm reads Late 14 min', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      await enterPin(tester, '2468');
      expect(repo.lastClock?.action, ClockAction.clockIn);
      expect(repo.lastClock?.pin, '2468');
      expect(find.text('Arun clocked in · Late 14 min'), findsOneWidget);
    });

    testWidgets('a colleague with no shift reads On time', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      await enterPin(tester, '3579');
      expect(find.text('Priya clocked in · On time'), findsOneWidget);
    });

    testWidgets('a PIN with no action picked asks for one and sends nothing', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await enterPin(tester, '2468');
      expect(find.byKey(const ValueKey('hr-clock-need-action')), findsOneWidget);
      expect(repo.lastClock, isNull);
    });

    testWidgets('CLOCK_SEQUENCE: clocking out someone who is not in', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await pick(tester, ClockAction.clockOut);
      await enterPin(tester, '2468');
      expect(find.byKey(const ValueKey('hr-clock-error')), findsOneWidget);
      expect(find.text("That isn't possible right now. The order is clock in, breaks, clock out."), findsOneWidget);
      // The dialog stays open for another try.
      expect(find.byKey(const ValueKey('hr-clock-pin')), findsOneWidget);
    });

    testWidgets('a wrong PIN says how many attempts are left', (tester) async {
      await pumpHost(tester, demoMyHr());
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      await enterPin(tester, '0000');
      expect(find.text('Wrong PIN. 4 attempts left.'), findsOneWidget);
    });

    testWidgets('five wrong PINs lock the pad', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      for (var i = 0; i < 5; i++) {
        await enterPin(tester, '0000');
      }
      expect(find.text('Too many wrong PINs. Try again in 15 min.'), findsOneWidget);
      // Locked: more digits do nothing.
      final before = repo.log.where((e) => e == 'clock').length;
      await enterPin(tester, '2468');
      expect(repo.log.where((e) => e == 'clock').length, before);
      // Tear the dialog down so its lockout timer is cancelled.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('PIN_AMBIGUOUS lists the people, then resends the same action and PIN with the picked id', (tester) async {
      final repo = demoMyHr();
      await pumpHost(tester, repo);
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      await enterPin(tester, mockSharedPin);
      expect(find.text('This PIN belongs to more than one person — pick your name'), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-pin')), findsNothing);
      expect(find.text('Priya'), findsOneWidget);
      expect(find.text('Daniel'), findsOneWidget);
      expect(repo.lastClock?.staffId, isNull);

      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-cand-sp-daniel')));
      expect(repo.lastClock?.action, ClockAction.clockIn);
      expect(repo.lastClock?.pin, mockSharedPin);
      expect(repo.lastClock?.staffId, 'sp-daniel');
      expect(find.text('Daniel clocked in · On time'), findsOneWidget);
    });

    testWidgets('Use a different PIN goes back to the pad', (tester) async {
      await pumpHost(tester, demoMyHr());
      await otherMode(tester);
      await pick(tester, ClockAction.clockIn);
      await enterPin(tester, mockSharedPin);
      await tapVisible(tester, find.byKey(const ValueKey('hr-clock-ambiguous-back')));
      expect(find.byKey(const ValueKey('hr-clock-pin')), findsOneWidget);
      expect(find.byKey(const ValueKey('hr-clock-ambiguous')), findsNothing);
    });

    testWidgets('a user without a staff profile only gets the PIN pad', (tester) async {
      await pumpHost(tester, demoMyHr(hasProfile: false));
      expect(find.byKey(const ValueKey('hr-clock-mode-me')), findsNothing);
      expect(find.byKey(const ValueKey('hr-clock-pin')), findsOneWidget);
      for (final a in ClockAction.all) {
        expect(find.byKey(ValueKey('hr-clock-pick-$a')), findsOneWidget);
      }
    });
  });
}
