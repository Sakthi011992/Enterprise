import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/platform/presentation/support/support_console_screen.dart';
import 'package:pos_billing/features/platform/presentation/support/support_session_screen.dart';

import 'platform_test_helpers.dart';

void main() {
  testWidgets('support console shows tenant health, the panel signals and the masked live logs', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const SupportConsoleScreen(), mocks: PltMocks()));
    await pltLoad(tester);

    expect(find.text('2 P1 incidents'), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-support-tenant-ten-2')), findsOneWidget);
    // The first tenant (Hop House) is selected: 18 % error rate, 7 failed payments.
    expect(tester.widget<Text>(find.byKey(const ValueKey('plt-sig-error-rate'))).data, '18%');
    expect(tester.widget<Text>(find.byKey(const ValueKey('plt-sig-failed-payments'))).data, '7');
    expect(find.byKey(const ValueKey('plt-logs')), findsOneWidget);
    expect(find.textContaining('GATEWAY_TIMEOUT', findRichText: true), findsWidgets);
    expect(find.textContaining('gateway status page', findRichText: true), findsOneWidget);
    expect(find.textContaining('masked before they leave the venue'), findsOneWidget);
    await pltUnmount(tester);
  });

  testWidgets('the live tail polls every 5 seconds and stops when the screen goes', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const SupportConsoleScreen(), mocks: mocks));
    await pltLoad(tester);
    expect(find.textContaining('payments retry 2/3', findRichText: true), findsOneWidget);
    expect(find.textContaining('payments retry 3/3', findRichText: true), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await pltLoad(tester);
    expect(find.textContaining('payments retry 3/3', findRichText: true), findsOneWidget);

    // Gone: no timer is left running (the test fails on a pending timer otherwise).
    await pltUnmount(tester);
  });

  testWidgets('a tenant that has not allowed log access shows why instead of logs', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const SupportConsoleScreen(), mocks: PltMocks()));
    await pltLoad(tester);

    await tapKey(tester, 'plt-support-tenant-ten-3');
    await pltLoad(tester);
    expect(find.byKey(const ValueKey('plt-logs-error')), findsOneWidget);
    expect(find.textContaining('has not allowed log access'), findsOneWidget);
    await pltUnmount(tester);
  });

  testWidgets('Request live session needs a reason and sends the request', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const SupportConsoleScreen(), mocks: mocks));
    await pltLoad(tester);

    await tapKey(tester, 'plt-request-session');
    expect(pressedOf(tester, 'plt-session-send'), isNull);
    await typeKey(tester, 'plt-session-reason', 'Payments failing at the bar');
    expect(pressedOf(tester, 'plt-session-send'), isNotNull);
    await tapKey(tester, 'plt-session-send');
    await pltLoad(tester);

    expect(mocks.support.log, contains('request:ten-2'));
    await waitToast(tester);
    await pltUnmount(tester);
  });

  testWidgets('session page: countdown runs, an action asks for confirmation, then runs', (tester) async {
    pltSurface(tester);
    var offset = Duration.zero;
    DateTime clock() => pltNow.add(offset);
    final mocks = PltMocks(clock: clock);
    await tester.pumpWidget(pltTestApp(
      child: const SupportSessionScreen(sessionId: 's-4821'),
      mocks: mocks,
      clock: clock,
    ));
    await pltLoad(tester);

    expect(find.byKey(const ValueKey('plt-session-title')), findsOneWidget);
    expect(find.textContaining('POS 1 prints KOTs twice'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('plt-countdown'))).data, contains('23:41'));

    // A minute later the next tick shows a minute less.
    offset = const Duration(minutes: 1);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Text>(find.byKey(const ValueKey('plt-countdown'))).data, contains('22:41'));

    // Cancel at the confirm: nothing runs.
    await tapKey(tester, 'plt-action-CLEAR_PRINT_QUEUE');
    expect(find.textContaining('Run “Clear print queue”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await pltLoad(tester);
    expect(mocks.support.log.where((e) => e.startsWith('action')), isEmpty);

    await tapKey(tester, 'plt-action-CLEAR_PRINT_QUEUE');
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Run')));
    await pltLoad(tester);
    expect(mocks.support.log, contains('action:s-4821:CLEAR_PRINT_QUEUE:-'));
    await waitToast(tester);

    // Roll back the flag named by the ticket.
    await tapKey(tester, 'plt-action-ROLLBACK_FLAG');
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Run')));
    await pltLoad(tester);
    expect(mocks.support.log, contains('action:s-4821:ROLLBACK_FLAG:printing.retry_v2'));
    await waitToast(tester);

    // Gone: the one-second ticker is cancelled.
    await pltUnmount(tester);
  });

  testWidgets('closing the ticket needs a customer message, then notifies and ends the session', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const SupportSessionScreen(sessionId: 's-4821'), mocks: mocks));
    await pltLoad(tester);

    await tapKey(tester, 'plt-close-ticket');
    expect(mocks.support.log.where((e) => e.startsWith('close')), isEmpty);
    await waitToast(tester);

    await typeKey(tester, 'plt-customer-message', 'We turned off the new print-retry setting.');
    await tapKey(tester, 'plt-close-ticket');
    expect(mocks.support.log, contains('close:tk-4821:FIXED_CONFIG'));
    expect(mocks.support.log, contains('end:s-4821'));
    await waitToast(tester);
    await pltUnmount(tester);
  });
}
