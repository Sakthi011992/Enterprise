import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/queue/data/mock_queue_repository.dart';
import 'package:pos_billing/features/queue/presentation/queue_host_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'queue_test_helpers.dart';

Future<void> pumpDesk(
  WidgetTester tester,
  MockQueueRepository repo, {
  Size size = const Size(1600, 1100),
  Session? session,
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(queueTestApp(repo: repo, session: session, child: const QueueHostScreen()));
  await tester.pumpAndSettle();
}

bool enabled(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed != null;

void main() {
  group('wide desk', () {
    testWidgets('shows the stats strip and the board rows', (tester) async {
      await pumpDesk(tester, demoQueue());
      expect(find.text('Walk-in queue'), findsOneWidget);
      // Six active rows, none of them closed.
      for (final t in ['W-008', 'W-009', 'W-010', 'W-011', 'W-012', 'W-013']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(tester.widget<Text>(find.byKey(const ValueKey('queue-stat-waiting-value'))).data, '6');
      expect(tester.widget<Text>(find.byKey(const ValueKey('queue-stat-avg-value'))).data, '18 min');
      expect(tester.widget<Text>(find.byKey(const ValueKey('queue-stat-longest-value'))).data, '34 min');
      expect(tester.widget<Text>(find.byKey(const ValueKey('queue-stat-seated-value'))).data, '41');
      expect(tester.widget<Text>(find.byKey(const ValueKey('queue-stat-noshow-value'))).data, '3');
      // Linked tab pill on W-009, WhatsApp column texts.
      expect(find.text('Tab T-08'), findsOneWidget);
      expect(find.text('Called · read'), findsOneWidget);
      expect(find.text('Replied “5 MIN”'), findsOneWidget);
      expect(find.text('SMS fallback'), findsOneWidget);
      expect(find.text('Called 3 min'), findsOneWidget);
    });

    testWidgets('suggestion banner names the table and best match; Call calls that party', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      expect(find.text('Table R5 (2 seats, Rooftop) is free'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('queue-suggestion-detail'))).data,
        'Best match: W-010 · Priya M. · 2 guests · prefers rooftop · waited 22 min',
      );
      expect(find.text('Call W-010'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('queue-call-suggested')));
      await tester.pumpAndSettle();

      expect(repo.log, contains('call:q-w010'));
      // W-010 is called now, so nothing is left to suggest for R5.
      expect(find.byKey(const ValueKey('queue-suggestion')), findsNothing);
      expect(find.text('Called 0 min'), findsOneWidget);
    });

    testWidgets('Pick another lists the parties that fit and calls the chosen one', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('queue-pick-another')));
      await tester.pumpAndSettle();
      // R5 has 2 seats: W-010 and W-012 are waiting parties of 2.
      expect(find.byKey(const ValueKey('pick-q-w010')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-q-w012')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-q-w009')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pick-q-w012')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('call:q-w012'));
    });

    testWidgets('each status offers its own actions', (tester) async {
      await pumpDesk(tester, demoQueue());
      // CALLED: Seat, Re-call, No-show.
      for (final a in ['seat', 'recall', 'noShow']) {
        expect(find.byKey(ValueKey('act-q-w008-$a')), findsOneWidget, reason: a);
      }
      expect(find.byKey(const ValueKey('act-q-w008-call')), findsNothing);
      // WAITING: Call, Edit, Cancel.
      for (final a in ['call', 'edit', 'cancel']) {
        expect(find.byKey(ValueKey('act-q-w009-$a')), findsOneWidget, reason: a);
      }
      expect(find.byKey(const ValueKey('act-q-w009-seat')), findsNothing);
      // ON_HOLD: Resume, Edit, Cancel.
      for (final a in ['resume', 'edit', 'cancel']) {
        expect(find.byKey(ValueKey('act-q-w011-$a')), findsOneWidget, reason: a);
      }
      expect(find.byKey(const ValueKey('act-q-w011-call')), findsNothing);
    });

    testWidgets('Resume, Re-call and Hold go to the API', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('act-q-w011-resume')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('resume:q-w011'));

      await tester.tap(find.byKey(const ValueKey('act-q-w008-recall')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('call:q-w008'));

      await tester.ensureVisible(find.byKey(const ValueKey('queue-menu-q-w012')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('queue-menu-q-w012')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-q-w012-hold')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('hold:q-w012'));
    });

    testWidgets('Cancel and No-show ask first', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('act-q-w012-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Cancel W-012?'), findsOneWidget);
      // Back out: nothing was sent.
      // The dialog has a ghost "Cancel" (back out) and a danger "Cancel" (confirm).
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(repo.log.where((l) => l.startsWith('cancel')), isEmpty);

      await tester.tap(find.byKey(const ValueKey('act-q-w008-noShow')));
      await tester.pumpAndSettle();
      expect(find.text('Mark W-008 as no-show?'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'No-show').last);
      await tester.pumpAndSettle();
      expect(repo.log, contains('no-show:q-w008'));
    });

    testWidgets('Seat lists free tables that fit, suggested first, and seats the party', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('queue-menu-q-w010')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-q-w010-seat')));
      await tester.pumpAndSettle();

      expect(find.text('Seat W-010 · Priya M.'), findsOneWidget);
      expect(find.byKey(const ValueKey('seat-table-t-r5')), findsOneWidget);
      expect(find.byKey(const ValueKey('seat-table-t-i3')), findsOneWidget);
      // Occupied tables are not offered.
      expect(find.byKey(const ValueKey('seat-table-t-r2')), findsNothing);
      expect(find.text('Suggested'), findsOneWidget);
      // R5 (the suggestion) is listed above I3.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('seat-table-t-r5'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('seat-table-t-i3'))).dy),
      );

      await tester.tap(find.byKey(const ValueKey('seat-confirm')));
      await tester.pumpAndSettle();
      expect(repo.lastSeat, (id: 'q-w010', tableId: 't-r5'));
      expect(find.byKey(const ValueKey('queue-token-q-w010')), findsNothing);
    });

    testWidgets('a table that is too small is not offered', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('act-q-w008-seat')));
      await tester.pumpAndSettle();
      // W-008 is a party of 4: R5 (2 seats) is out, I3 (4 seats) is in.
      expect(find.byKey(const ValueKey('seat-table-t-r5')), findsNothing);
      expect(find.byKey(const ValueKey('seat-table-t-i3')), findsOneWidget);
    });

    testWidgets('a taken table shows the friendly message', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('act-q-w008-seat')));
      await tester.pumpAndSettle();
      repo.failNext = const ApiError(status: 409, code: 'TABLE_OCCUPIED', message: 'Table taken');
      await tester.tap(find.byKey(const ValueKey('seat-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('That table was just taken. Pick another table.'), findsOneWidget);
    });

    testWidgets('link-tab picker lists open tabs that are free to link', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('queue-menu-q-w010')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-q-w010-linkTab')));
      await tester.pumpAndSettle();
      // T-08 already belongs to W-009.
      expect(find.byKey(const ValueKey('link-tab-tab-t08')), findsNothing);
      expect(find.byKey(const ValueKey('link-tab-tab-t09')), findsOneWidget);
      expect(find.byKey(const ValueKey('link-tab-tab-t11')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('link-tab-tab-t09')));
      await tester.pumpAndSettle();
      expect(repo.lastLink, (id: 'q-w010', tabId: 'tab-t09'));
      expect(find.text('Tab T-09'), findsOneWidget);
    });

    testWidgets('messages sheet shows the log, and works with VIEW only', (tester) async {
      final repo = demoQueue();
      await pumpDesk(
        tester,
        repo,
        session: queueSession(permissions: {Perm.guestsQueue: grant(AccessLevel.view)}),
      );
      await tester.tap(find.byKey(const ValueKey('queue-menu-q-w011')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-q-w011-messages')));
      await tester.pumpAndSettle();
      expect(find.text('Messages · W-011 Vikram'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-message-m2-q-w011')), findsOneWidget);
      expect(find.text('5 MIN'), findsWidgets);
    });

    testWidgets('without EDIT the actions are disabled and the banner cannot call', (tester) async {
      await pumpDesk(
        tester,
        demoQueue(),
        session: queueSession(permissions: {Perm.guestsQueue: grant(AccessLevel.view)}),
      );
      expect(enabled(tester, 'act-q-w009-call'), isFalse);
      expect(enabled(tester, 'act-q-w008-seat'), isFalse);
      expect(enabled(tester, 'queue-call-suggested'), isFalse);
      expect(enabled(tester, 'queue-pause'), isFalse);
      // Settings need admin.settings, which this session lacks.
      expect(find.byKey(const ValueKey('queue-settings-link')), findsNothing);
    });

    testWidgets('Pause queue calls the API and shows the paused banner', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      expect(find.text('Pause queue'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('queue-pause')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('pause:true'));
      expect(find.byKey(const ValueKey('queue-paused-banner')), findsOneWidget);
      expect(find.text('Resume queue'), findsWidgets);
    });

    testWidgets('Edit loads the party into the side panel and saves only what changed', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo);
      await tester.tap(find.byKey(const ValueKey('act-q-w012-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Edit W-012'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('party-pill-3')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('queue-create')));
      await tester.tap(find.byKey(const ValueKey('queue-create')));
      await tester.pumpAndSettle();
      expect(repo.lastUpdate, {'partySize': 3});
      expect(find.text('Edit W-012'), findsNothing);
    });

    testWidgets('the replies feed lists guest replies', (tester) async {
      await pumpDesk(tester, demoQueue());
      expect(find.byKey(const ValueKey('queue-reply-q-w011')), findsOneWidget);
      final line = tester.widget<Text>(find.byKey(const ValueKey('queue-reply-q-w011')));
      expect(line.textSpan!.toPlainText(), 'W-011 Vikram · “5 MIN” · grace extended once');
    });
  });

  group('phone desk', () {
    testWidgets('shows cards, no table, and a New token button', (tester) async {
      await pumpDesk(tester, demoQueue(), size: const Size(390, 844));
      expect(find.byKey(const ValueKey('queue-card-q-w008')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AppDataTable), findsNothing);
      expect(find.byKey(const ValueKey('queue-new-token-fab')), findsOneWidget);
      // The side panel does not exist on the phone layout.
      expect(find.byKey(const ValueKey('queue-token-panel')), findsNothing);
      expect(find.byKey(const ValueKey('queue-suggestion-t-r5')), findsOneWidget);
    });

    testWidgets('New token opens the full-screen form with Print paper token and Create token', (tester) async {
      await pumpDesk(tester, demoQueue(), size: const Size(390, 844));
      await tester.tap(find.byKey(const ValueKey('queue-new-token-fab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('queue-new-token-screen')), findsOneWidget);
      expect(find.text('New walk-in token'), findsOneWidget);
      expect(find.text('Print paper token'), findsOneWidget);
      expect(find.text('Create token'), findsOneWidget);
      expect(enabled(tester, 'queue-create'), isFalse);
    });

    testWidgets('a card keeps its actions', (tester) async {
      final repo = demoQueue();
      await pumpDesk(tester, repo, size: const Size(390, 844));
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('act-q-w009-call')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('act-q-w009-call')));
      await tester.pumpAndSettle();
      expect(repo.log, contains('call:q-w009'));
    });

    testWidgets('no permission shows the empty state', (tester) async {
      await pumpDesk(tester, demoQueue(), size: const Size(390, 844), session: queueSession(permissions: const {}));
      expect(find.text('You can’t see the walk-in queue on this device.'), findsOneWidget);
    });
  });
}
