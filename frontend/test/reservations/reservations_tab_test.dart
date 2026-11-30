import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/reservations/data/mock_reservations_repository.dart';
import 'package:pos_billing/features/reservations/presentation/reservations_tab.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'res_test_utils.dart';

Future<MockReservationsRepository> _pumpTab(
  WidgetTester tester, {
  MockReservationsRepository? repo,
  Session? session,
  Size size = const Size(1300, 1800),
}) async {
  useSurface(tester, size);
  final r = repo ?? demoReservations();
  await tester.pumpWidget(resTestApp(child: const ReservationsTab(), repo: r, session: session));
  await settle(tester);
  return r;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await settle(tester);
}

void main() {
  testWidgets('lists the three bookings of the Customers board', (tester) async {
    await _pumpTab(tester);

    expect(find.text('Today’s reservations'), findsOneWidget);
    expect(find.text('Birthday · Kavya'), findsOneWidget);
    expect(find.text('Arjun N'), findsOneWidget);
    expect(find.text('Match night group'), findsOneWidget);
    expect(find.text('R7 + R8'), findsOneWidget);
    expect(find.text('R9'), findsOneWidget);
    expect(find.text('₹5,000 paid'), findsOneWidget);
    expect(find.text('₹1,000 paid'), findsOneWidget);
    expect(find.text('8:00 pm'), findsOneWidget);
    expect(find.text('9:30 pm'), findsOneWidget);
    expect(find.text('10:00 pm'), findsOneWidget);
    expect(find.text('3 bookings · 26 guests'), findsOneWidget);
    // The unassigned booking says so.
    expect(find.byKey(const ValueKey('res-needs-tables-res-3')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('res-status-res-1')), matching: find.text('Seated')),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('res-status-res-2')), matching: find.text('Confirmed')),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('res-status-res-3')), matching: find.text('Unconfirmed')),
        findsOneWidget);
    expect(find.text('Confirmation · read'), findsOneWidget);
  });

  testWidgets('each state offers its own actions', (tester) async {
    await _pumpTab(tester);

    bool has(String name, String id) => find.byKey(ValueKey('res-$name-$id')).evaluate().isNotEmpty;

    // Seated: complete and edit.
    expect(has('complete', 'res-1'), isTrue);
    expect(has('edit', 'res-1'), isTrue);
    expect(has('seat', 'res-1'), isFalse);
    expect(has('cancel', 'res-1'), isFalse);
    // Confirmed: seat, remind, edit, cancel.
    expect(has('seat', 'res-2'), isTrue);
    expect(has('remind', 'res-2'), isTrue);
    expect(has('edit', 'res-2'), isTrue);
    expect(has('cancel', 'res-2'), isTrue);
    expect(has('confirm', 'res-2'), isFalse);
    // Unconfirmed: confirm, remind, edit, cancel, but no seat.
    expect(has('confirm', 'res-3'), isTrue);
    expect(has('remind', 'res-3'), isTrue);
    expect(has('cancel', 'res-3'), isTrue);
    expect(has('seat', 'res-3'), isFalse);
  });

  testWidgets('Confirm moves an unconfirmed booking to Confirmed', (tester) async {
    final repo = await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-confirm-res-3'));

    expect(repo.log, contains('confirm:res-3'));
    expect(find.descendant(of: find.byKey(const ValueKey('res-status-res-3')), matching: find.text('Confirmed')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('res-confirm-res-3')), findsNothing);
    expect(find.text('Match night group confirmed.'), findsOneWidget);
  });

  testWidgets('Seat calls the seat endpoint and toasts the tables', (tester) async {
    final repo = await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-seat-res-2'));

    expect(repo.log, contains('seat:res-2'));
    expect(find.text('Arjun N seated at R9.'), findsOneWidget);
  });

  testWidgets('Send reminder calls remind', (tester) async {
    final repo = await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-remind-res-3'));

    expect(repo.log, contains('remind:res-3'));
    expect(find.text('Reminder sent to Match night group.'), findsOneWidget);
  });

  testWidgets('Cancel asks what happens to a paid deposit', (tester) async {
    final repo = await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-cancel-res-2'));

    expect(find.byKey(const ValueKey('res-close-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('res-close-deposit')), findsOneWidget);
    expect(find.byKey(const ValueKey('res-close-reason')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('res-close-confirm')));
    await settle(tester);

    expect(repo.log, contains('cancel:res-2'));
    expect(repo.lastCancelDeposit, 'REFUNDED');
    expect(find.descendant(of: find.byKey(const ValueKey('res-status-res-2')), matching: find.text('Cancelled')),
        findsOneWidget);
    // Closed: no actions left.
    expect(find.byKey(const ValueKey('res-edit-res-2')), findsNothing);
  });

  testWidgets('Cancel without a paid deposit has no deposit choice; backing out changes nothing', (tester) async {
    final repo = await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-cancel-res-3'));
    expect(find.byKey(const ValueKey('res-close-deposit')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('res-close-back')));
    await settle(tester);
    expect(repo.log, isEmpty);
    expect(find.byKey(const ValueKey('res-close-dialog')), findsNothing);
  });

  testWidgets('No-show appears once the time has passed and keeps the deposit by default', (tester) async {
    // Yesterday's bookings are all in the past.
    final repo = demoReservations(now: DateTime.now().subtract(const Duration(days: 1)));
    await _pumpTab(tester, repo: repo);
    expect(find.byKey(const ValueKey('res-row-res-2')), findsNothing);

    await _tap(tester, const ValueKey('res-day-prev'));
    expect(find.text('Reservations · ${_dayLabel(DateTime.now().subtract(const Duration(days: 1)))}'),
        findsOneWidget);
    await _tap(tester, const ValueKey('res-no-show-res-2'));
    await tester.tap(find.byKey(const ValueKey('res-close-confirm')));
    await settle(tester);

    expect(repo.log, contains('no-show:res-2'));
    expect(repo.lastNoShowDeposit, 'FORFEITED');
  });

  testWidgets('a failed action shows the localised message', (tester) async {
    final repo = await _pumpTab(tester);
    await tester.pump();
    repo.failNext = const ApiError(
      status: 409,
      code: 'TABLE_OCCUPIED',
      message: 'x',
      details: {'tableId': 't-r9'},
    );
    await _tap(tester, const ValueKey('res-seat-res-2'));
    // Table names load with the form; without them the generic text is used.
    expect(find.text('A table of this booking is occupied right now.'), findsOneWidget);
  });

  testWidgets('view-only access shows the list without New or actions', (tester) async {
    await _pumpTab(
      tester,
      session: resSession(permissions: {Perm.reservations: grant(AccessLevel.view)}),
    );
    expect(find.text('Arjun N'), findsOneWidget);
    expect(find.byKey(const ValueKey('res-new')), findsNothing);
    expect(find.byKey(const ValueKey('res-seat-res-2')), findsNothing);
    expect(find.byKey(const ValueKey('res-edit-res-2')), findsNothing);
  });

  testWidgets('without the reservations permission the tab says so', (tester) async {
    await _pumpTab(tester, session: resSession(permissions: {Perm.adminSettings: grant(AccessLevel.edit)}));
    expect(find.text('You can’t see reservations.'), findsOneWidget);
    expect(find.text('Arjun N'), findsNothing);
  });

  testWidgets('another day with no bookings shows the empty state', (tester) async {
    await _pumpTab(tester);
    await _tap(tester, const ValueKey('res-day-next'));
    expect(find.byKey(const ValueKey('res-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('res-today')), findsOneWidget);
    await _tap(tester, const ValueKey('res-today'));
    expect(find.text('Arjun N'), findsOneWidget);
  });

  testWidgets('on a phone the rows are cards and New opens a full-screen form', (tester) async {
    await _pumpTab(tester, size: const Size(400, 2400));
    expect(find.text('Arjun N'), findsOneWidget);
    expect(find.text('Party'), findsNothing); // no table header on cards
    await _tap(tester, const ValueKey('res-new'));
    expect(find.byKey(const ValueKey('res-form-screen')), findsOneWidget);
    expect(find.text('New reservation'), findsWidgets);
  });
}

String _dayLabel(DateTime d) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
}
