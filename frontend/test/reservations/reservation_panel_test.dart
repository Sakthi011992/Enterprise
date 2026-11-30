import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/reservations/data/mock_reservations_repository.dart';
import 'package:pos_billing/features/reservations/data/reservation_models.dart';
import 'package:pos_billing/features/reservations/presentation/reservations_tab.dart';
import 'package:pos_billing/features/reservations/presentation/slot_grid.dart';

import '../ui/test_harness.dart';
import 'res_test_utils.dart';

Future<MockReservationsRepository> _openNew(WidgetTester tester) async {
  useSurface(tester, const Size(1400, 2600));
  final repo = demoReservations();
  await tester.pumpWidget(resTestApp(child: const ReservationsTab(), repo: repo));
  await settle(tester);
  await tester.tap(find.byKey(const ValueKey('res-new')));
  await settle(tester);
  return repo;
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(fieldIn(ValueKey(key)), text);
  await tester.pump();
  await settle(tester);
}

Future<void> _fillGuest(WidgetTester tester, String name) async {
  await _enter(tester, 'res-name', name);
  await _enter(tester, 'res-phone', '9876543210');
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await settle(tester);
}

const _save = ValueKey('res-form-save');

void main() {
  testWidgets('the panel opens beside the list with live slots', (tester) async {
    await _openNew(tester);

    expect(find.byKey(const ValueKey('res-panel')), findsOneWidget);
    expect(find.text('Arjun N'), findsOneWidget); // list still visible
    expect(find.byKey(const Key('res-slot-1800')), findsOneWidget);
    expect(find.byKey(const Key('res-slot-2330')), findsOneWidget);
    expect(buttonEnabled(tester, _save), isFalse);
  });

  testWidgets('full slots are disabled: nothing fits a party of 12', (tester) async {
    await _openNew(tester);
    await _enter(tester, 'res-name', 'Big group');
    await _enter(tester, 'res-party', '12');

    await tester.tap(find.byKey(const Key('res-slot-1800')));
    await settle(tester);
    expect(buttonEnabled(tester, _save), isFalse);
    expect(find.byKey(const ValueKey('res-tables-hint')), findsNothing);
  });

  testWidgets('the slot grid strikes out full times and ignores taps on them', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(TokenTheme(
      tokens: testTokens.light,
      child: MaterialApp(
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: Scaffold(
          body: SlotGrid(
            slots: [
              SlotOption(start: DateTime(2026, 11, 28, 19), available: true),
              SlotOption(start: DateTime(2026, 11, 28, 19, 30), available: false),
            ],
            selected: DateTime(2026, 11, 28, 19),
            onSelect: (d) => picked = d,
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('res-slot-1930')));
    await tester.pump();
    expect(picked, isNull);
    final struck = tester.widget<Text>(find.text('7:30 pm'));
    expect(struck.style?.decoration, TextDecoration.lineThrough);
    await tester.tap(find.byKey(const Key('res-slot-1900')));
    expect(picked, DateTime(2026, 11, 28, 19));
  });

  testWidgets('choosing a time preselects the suggested table and creates the booking', (tester) async {
    final repo = await _openNew(tester);
    await _enter(tester, 'res-name', 'Deepa');
    await _enter(tester, 'res-phone', '98765 43210');
    expect(buttonEnabled(tester, _save), isFalse); // no time yet

    await _tap(tester, const Key('res-slot-1800'));
    // Party of 2 and no area: the smallest table that fits is B1 (2 seats).
    final b1 = tester.widget<FilterChip>(find.byKey(const ValueKey('res-table-t-b1')));
    expect(b1.selected, isTrue);
    expect(buttonEnabled(tester, _save), isTrue);

    await _tap(tester, _save);

    final draft = repo.lastCreate!;
    expect(draft.guestName, 'Deepa');
    expect(draft.phone, '9876543210');
    expect(draft.partySize, 2);
    expect(draft.tableIds, ['t-b1']);
    expect(draft.status, ReservationStatuses.confirmed);
    expect(draft.whatsappConsent, isTrue);
    expect(draft.deposit, isNull);
    expect(draft.startAt.hour, 18);
    // The panel closes and the list shows the new booking.
    expect(find.byKey(const ValueKey('res-panel')), findsNothing);
    expect(find.text('Deepa'), findsOneWidget);
    expect(find.text('Booking for Deepa saved.'), findsOneWidget);
  });

  testWidgets('tables can be changed and joined', (tester) async {
    final repo = await _openNew(tester);
    await _fillGuest(tester, 'Deepa');
    await _enter(tester, 'res-party', '8');
    await _tap(tester, const Key('res-slot-1800'));

    // Deselect the suggestion and join I1 + I2 instead.
    await _tap(tester, const ValueKey('res-table-t-i3'));
    await _tap(tester, const ValueKey('res-table-t-i1'));
    await _tap(tester, const ValueKey('res-table-t-i2'));
    await _tap(tester, _save);

    expect(repo.lastCreate!.tableIds!.toSet(), {'t-i1', 't-i2'});
  });

  testWidgets('a deposit section appears at party 6 with the amount prefilled', (tester) async {
    final repo = await _openNew(tester);
    expect(find.byKey(const ValueKey('res-deposit-section')), findsNothing);

    await _fillGuest(tester, 'Arjun');
    await _enter(tester, 'res-party', '6');
    expect(find.byKey(const ValueKey('res-deposit-section')), findsOneWidget);
    expect(tester.widget<TextField>(fieldIn(const ValueKey('res-deposit-amount'))).controller!.text, '1500');

    await _tap(tester, const Key('res-slot-1800'));
    await _tap(tester, const ValueKey('res-deposit-method-UPI'));
    await _enter(tester, 'res-deposit-ref', 'UTR123');
    await _tap(tester, _save);

    final deposit = repo.lastCreate!.deposit!;
    expect(deposit.amount, '1500.00');
    expect(deposit.method, 'UPI');
    expect(deposit.reference, 'UTR123');
  });

  testWidgets('turning the deposit off sends none; an empty amount blocks Save', (tester) async {
    final repo = await _openNew(tester);
    await _fillGuest(tester, 'Arjun');
    await _enter(tester, 'res-party', '6');
    await _tap(tester, const Key('res-slot-1800'));

    await _enter(tester, 'res-deposit-amount', '');
    expect(buttonEnabled(tester, _save), isFalse);
    await _enter(tester, 'res-deposit-amount', '1000');
    expect(buttonEnabled(tester, _save), isTrue);

    await _tap(tester, const ValueKey('res-deposit-on'));
    expect(find.byKey(const ValueKey('res-deposit-amount')), findsNothing);
    await _tap(tester, _save);
    expect(repo.lastCreate!.deposit, isNull);
  });

  testWidgets('name, number and consent gate Save', (tester) async {
    await _openNew(tester);
    await _tap(tester, const Key('res-slot-1800'));
    expect(buttonEnabled(tester, _save), isFalse); // name missing

    await _enter(tester, 'res-name', 'Deepa');
    // Consent starts ticked and there is no number.
    expect(buttonEnabled(tester, _save), isFalse);
    expect(find.text('WhatsApp needs a mobile number'), findsOneWidget);

    await _tap(tester, const ValueKey('res-consent'));
    expect(buttonEnabled(tester, _save), isTrue);

    await _enter(tester, 'res-phone', '12345');
    expect(find.text('Enter a 10-digit mobile number'), findsOneWidget);
    expect(buttonEnabled(tester, _save), isFalse);
  });

  testWidgets('a table conflict names the tables', (tester) async {
    final repo = await _openNew(tester);
    repo.failNextSave = const ApiError(
      status: 409,
      code: 'TABLE_CONFLICT',
      message: 'x',
      details: {'tableIds': ['t-b1']},
    );
    await _enter(tester, 'res-name', 'Deepa');
    await _enter(tester, 'res-phone', '9876543210');
    await _tap(tester, const Key('res-slot-1800'));
    await _tap(tester, _save);

    expect(find.byKey(const ValueKey('res-form-error')), findsOneWidget);
    expect(find.text('B1 is already booked at that time.'), findsOneWidget);
    // The form stays open so the host can pick other tables.
    expect(find.byKey(const ValueKey('res-panel')), findsOneWidget);
  });

  testWidgets('editing sends only what changed and keeps the phone', (tester) async {
    useSurface(tester, const Size(1400, 2600));
    final repo = demoReservations();
    await tester.pumpWidget(resTestApp(child: const ReservationsTab(), repo: repo));
    await settle(tester);
    await _tap(tester, const ValueKey('res-edit-res-2'));

    expect(find.text('Edit reservation'), findsWidgets);
    expect(tester.widget<TextField>(fieldIn(const ValueKey('res-name'))).controller!.text, 'Arjun N');
    expect(find.text('Leave empty to keep 98•••••30'), findsOneWidget);
    // The booking's own deposit is shown, not asked for again.
    expect(find.byKey(const ValueKey('res-deposit-paid')), findsOneWidget);
    expect(find.byKey(const ValueKey('res-deposit-section')), findsNothing);
    // Its own 9:30 pm slot is selectable even though its table is "taken".
    expect(find.byKey(const Key('res-slot-2130')), findsOneWidget);
    expect(buttonEnabled(tester, _save), isTrue);

    await _enter(tester, 'res-name', 'Arjun Nair');
    await _tap(tester, _save);

    expect(repo.lastUpdate, {'guestName': 'Arjun Nair'});
    expect(find.text('Arjun Nair'), findsOneWidget);
  });
}
