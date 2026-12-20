import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/accounting_providers.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/day_close_tab.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'accounting_test_helpers.dart';

Future<void> pumpTab(
  WidgetTester tester,
  MockAccountingRepository repo, {
  Session? session,
  Size size = const Size(1500, 1500),
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    session: session,
    child: const Scaffold(body: DayCloseTab()),
  ));
  await tester.pumpAndSettle();
}

/// The board's count: 58 x 500, 31 x 200, 24 x 100, 8 x 50 and ₹120 in coins.
Future<void> enterBoardCount(WidgetTester tester) async {
  await typeInto(tester, find.byKey(const ValueKey('acc-den-500')), '58');
  await typeInto(tester, find.byKey(const ValueKey('acc-den-200')), '31');
  await typeInto(tester, find.byKey(const ValueKey('acc-den-100')), '24');
  await typeInto(tester, find.byKey(const ValueKey('acc-den-50')), '8');
  await typeInto(tester, find.byKey(const ValueKey('acc-den-coins')), '120');
}

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

void main() {
  group('Z-report table', () {
    testWidgets('shows the board figures before anything is counted', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(textOf(tester, 'acc-z-title'), 'Z-report · Fri 20 Nov');
      expect(find.text('Not closed'), findsOneWidget);
      for (final method in ['Cash', 'Card (EDC batch)', 'UPI', 'House accounts']) {
        expect(find.text(method), findsWidgets, reason: method);
      }
      expect(find.text('₹38,450'), findsOneWidget);
      expect(find.text('₹61,870'), findsWidgets);
      expect(find.text('₹15,500'), findsOneWidget);
      expect(find.text('On credit'), findsOneWidget);
      expect(textOf(tester, 'acc-z-total-expected'), '₹2,08,120');
      expect(textOf(tester, 'acc-z-cash-counted'), '—');
      expect(textOf(tester, 'acc-z-voids'), 'Voids ₹1,840 (3)');
      expect(textOf(tester, 'acc-z-discounts'), 'Discounts ₹6,210 (11)');
      expect(textOf(tester, 'acc-z-comps'), 'Comps ₹2,300 (4)');
      expect(textOf(tester, 'acc-z-refunds'), 'Refunds ₹840 (1)');
      expect(textOf(tester, 'acc-z-paid-ins'), 'Paid in ₹1,500');
      expect(textOf(tester, 'acc-z-paid-outs'), 'Paid out ₹200');
      expect(textOf(tester, 'acc-z-drawer-expenses'), 'Drawer expenses ₹1,800');
    });

    testWidgets('keeps the page to the count and the close (expenses live in Accounting)', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(find.byKey(const ValueKey('acc-count-card')), findsOneWidget);
      expect(find.text('Expenses this week'), findsNothing);
    });

    testWidgets('narrow screens stack the panels and still show the table', (tester) async {
      await pumpTab(tester, demoAccounting(), size: const Size(500, 3000));
      expect(find.byKey(const ValueKey('acc-z-table')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-close-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a load failure offers a retry', (tester) async {
      final repo = demoAccounting()..failNext = const ApiError(status: 0, message: 'offline');
      await pumpTab(tester, repo);
      expect(find.text('Can’t reach the server. Check the connection and try again.'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-z-table')), findsOneWidget);
    });
  });

  group('denomination count', () {
    testWidgets('adds up to the board total and shows the shortfall', (tester) async {
      await pumpTab(tester, demoAccounting());
      await enterBoardCount(tester);
      expect(textOf(tester, 'acc-den-500-amount'), '₹29,000');
      expect(textOf(tester, 'acc-den-200-amount'), '₹6,200');
      expect(textOf(tester, 'acc-den-100-amount'), '₹2,400');
      expect(textOf(tester, 'acc-den-50-amount'), '₹400');
      expect(textOf(tester, 'acc-den-coins-amount'), '₹120');
      expect(textOf(tester, 'acc-dc-counted'), '₹38,120');
      expect(textOf(tester, 'acc-dc-difference'), '−₹330');
      // The Z table follows the count live.
      expect(textOf(tester, 'acc-z-cash-counted'), '₹38,120');
      expect(textOf(tester, 'acc-z-cash-diff'), '−₹330');
      expect(textOf(tester, 'acc-z-total-counted'), '₹1,92,290');
      expect(textOf(tester, 'acc-dc-opening-float'), '₹5,000 carried forward');
    });

    testWidgets('a matching count has no difference and asks for no reason', (tester) async {
      await pumpTab(tester, demoAccounting());
      await typeInto(tester, find.byKey(const ValueKey('acc-den-500')), '58');
      await typeInto(tester, find.byKey(const ValueKey('acc-den-200')), '31');
      await typeInto(tester, find.byKey(const ValueKey('acc-den-100')), '24');
      await typeInto(tester, find.byKey(const ValueKey('acc-den-50')), '17');
      expect(textOf(tester, 'acc-dc-counted'), '₹38,450');
      expect(textOf(tester, 'acc-z-cash-diff'), '₹0');
      expect(find.byKey(const ValueKey('acc-dc-reason-label')), findsNothing);
      expect(find.byKey(const ValueKey('acc-reason-0')), findsNothing);
    });

    testWidgets('bad input counts as zero instead of breaking the total', (tester) async {
      await pumpTab(tester, demoAccounting());
      await typeInto(tester, find.byKey(const ValueKey('acc-den-500')), '-4');
      await typeInto(tester, find.byKey(const ValueKey('acc-den-200')), 'abc');
      await typeInto(tester, find.byKey(const ValueKey('acc-den-coins')), '1.5.5');
      expect(textOf(tester, 'acc-dc-counted'), '₹0');
    });

    testWidgets('Save count keeps the count on this device', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(pressedOf(tester, 'acc-save-count'), isNull);
      await enterBoardCount(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('acc-save-count')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('acc-save-count')));
      await tester.pumpAndSettle();
      expect(find.text('Count saved on this device.'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.byType(DayCloseTab)));
      expect(container.read(savedCountProvider('today'))?.total, 38120);
    });

    testWidgets('a saved count is there when the tab opens again', (tester) async {
      final repo = demoAccounting();
      final show = ValueNotifier<bool>(true);
      useSurface(tester, const Size(1500, 1500));
      await tester.pumpWidget(accountingTestApp(
        repo: repo,
        child: ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (_, visible, __) => Scaffold(body: visible ? const DayCloseTab() : const SizedBox.shrink()),
        ),
      ));
      await tester.pumpAndSettle();
      await enterBoardCount(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('acc-save-count')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('acc-save-count')));
      await tester.pumpAndSettle();

      show.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-den-500')), findsNothing);
      show.value = true;
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('acc-den-500'))).controller!.text, '58');
      expect(tester.widget<TextField>(find.byKey(const ValueKey('acc-den-coins'))).controller!.text, '120');
      expect(textOf(tester, 'acc-dc-counted'), '₹38,120');
    });
  });

  group('reason, PIN and lock', () {
    testWidgets('above the tolerance the reason is required before the lock enables', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(pressedOf(tester, 'acc-lock'), isNull);
      await enterBoardCount(tester);
      expect(find.text('Reason for −₹330 difference'), findsOneWidget);
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      // PIN alone is not enough.
      expect(pressedOf(tester, 'acc-lock'), isNull);
      expect(find.text('Choose a reason for the difference to lock the day.'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      expect(pressedOf(tester, 'acc-lock'), isNotNull);
    });

    testWidgets('Other needs a note', (tester) async {
      await pumpTab(tester, demoAccounting());
      await enterBoardCount(tester);
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-2')));
      expect(pressedOf(tester, 'acc-lock'), isNull);
      expect(find.text('Add a note to explain the difference.'), findsOneWidget);
      await typeInto(tester, fieldIn('acc-reason-note'), 'Bank run');
      expect(pressedOf(tester, 'acc-lock'), isNotNull);
    });

    testWidgets('the manager PIN is required too', (tester) async {
      await pumpTab(tester, demoAccounting());
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      expect(pressedOf(tester, 'acc-lock'), isNull);
      expect(find.text('Enter the manager PIN to lock the day.'), findsOneWidget);
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      expect(pressedOf(tester, 'acc-lock'), isNotNull);
    });

    testWidgets('inside the tolerance no reason is needed', (tester) async {
      final repo = MockAccountingRepository(
        now: boardNow,
        basics: const AccountingBasics(cashDifferenceTolerance: 500),
      );
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      expect(find.text('A reason is optional within ₹500.'), findsOneWidget);
      expect(pressedOf(tester, 'acc-lock'), isNotNull);
    });

    testWidgets('no PIN field when the config does not ask for one', (tester) async {
      final repo = MockAccountingRepository(
        now: boardNow,
        basics: const AccountingBasics(lockRequiresPin: false),
      );
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      expect(find.byKey(const ValueKey('acc-pin')), findsNothing);
      expect(pressedOf(tester, 'acc-lock'), isNotNull);
    });

    testWidgets('lock flow: confirm, send the count, reason and PIN, then the day is locked', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      await tapVisible(tester, find.byKey(const ValueKey('acc-lock')));

      // The confirmation names the day.
      expect(find.text('Lock Fri 20 Nov?'), findsOneWidget);
      expect(repo.lastLock, isNull);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(AppButton, 'Lock day'),
      ));
      await tester.pumpAndSettle();

      final sent = repo.lastLock!;
      expect(sent.date, '2026-11-20');
      expect(sent.denominations, {'500': 58, '200': 31, '100': 24, '50': 8, 'coins': '120.00'});
      expect(sent.differenceReason, 'Change given wrongly');
      expect(sent.managerPin, '4321');
      expect(sent.nextOpeningFloat, '5000.00');

      // Locked: read-only, with the counted cash from the server.
      expect(find.text('Locked'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-lock')), findsNothing);
      expect(find.byKey(const ValueKey('acc-den-500')), findsNothing);
      expect(find.byKey(const ValueKey('acc-pin')), findsNothing);
      expect(find.byKey(const ValueKey('acc-dc-locked-note')), findsOneWidget);
      expect(textOf(tester, 'acc-dc-locked-counted'), '₹38,120');
      expect(textOf(tester, 'acc-z-cash-counted'), '₹38,120');
      expect(textOf(tester, 'acc-z-cash-diff'), '−₹330');
    });

    testWidgets('ledger warnings from the lock are shown once the day is locked', (tester) async {
      final repo = demoAccounting()..lockWarnings = const ['UNBALANCED_TO_SUSPENSE'];
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      await tapVisible(tester, find.byKey(const ValueKey('acc-lock')));
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(AppButton, 'Lock day'),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('acc-lock-warning')), findsOneWidget);
      expect(find.textContaining('posted to suspense'), findsOneWidget);
    });

    testWidgets('a note after a chip is sent with it', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-1')));
      await typeInto(tester, fieldIn('acc-reason-note'), 'courier');
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      await tapVisible(tester, find.byKey(const ValueKey('acc-lock')));
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(AppButton, 'Lock day'),
      ));
      await tester.pumpAndSettle();
      expect(repo.lastLock!.differenceReason, 'Unrecorded payout: courier');
    });

    testWidgets('declining the confirmation sends nothing', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      await typeInto(tester, fieldIn('acc-pin'), '4321');
      await tapVisible(tester, find.byKey(const ValueKey('acc-lock')));
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(AppButton, 'Cancel'),
      ));
      await tester.pumpAndSettle();
      expect(repo.lastLock, isNull);
      expect(find.text('Not closed'), findsOneWidget);
    });

    testWidgets('a wrong PIN keeps the day open and says so', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await enterBoardCount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('acc-reason-0')));
      await typeInto(tester, fieldIn('acc-pin'), '1111');
      await tapVisible(tester, find.byKey(const ValueKey('acc-lock')));
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(AppButton, 'Lock day'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('That manager PIN is not valid.'), findsOneWidget);
      expect(find.text('Not closed'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-lock')), findsOneWidget);
      // The PIN is cleared so it has to be typed again.
      expect(pressedOf(tester, 'acc-lock'), isNull);
    });
  });

  group('locked and view-only', () {
    testWidgets('a locked day opens read-only', (tester) async {
      final repo = demoAccounting();
      await lockBoardDay(repo);
      await pumpTab(tester, repo);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.text('Day locked'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-lock')), findsNothing);
      expect(find.byKey(const ValueKey('acc-save-count')), findsNothing);
      expect(find.byKey(const ValueKey('acc-den-500')), findsNothing);
      expect(textOf(tester, 'acc-z-cash-counted'), '₹38,120');
    });

    test('a second lock of the same day is refused with DAY_LOCKED', () async {
      final repo = demoAccounting();
      await lockBoardDay(repo);
      await expectLater(
        lockBoardDay(repo),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'DAY_LOCKED')),
      );
    });

    testWidgets('a user with reports view only can see the day but not lock it', (tester) async {
      await pumpTab(
        tester,
        demoAccounting(),
        session: accountingSession(permissions: {Perm.reportsView: grant(AccessLevel.view)}),
      );
      expect(find.byKey(const ValueKey('acc-z-table')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-lock')), findsNothing);
      expect(find.byKey(const ValueKey('acc-save-count')), findsNothing);
      expect(find.text('You can view the Z-report but not lock the day.'), findsOneWidget);
    });
  });
}
