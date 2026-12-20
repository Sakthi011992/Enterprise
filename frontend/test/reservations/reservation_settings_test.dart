import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/shell/nav_registry.dart';
import 'package:pos_billing/features/reservations/data/mock_reservations_repository.dart';
import 'package:pos_billing/features/reservations/presentation/reservation_settings_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'res_test_utils.dart';

Future<void> _pump(WidgetTester tester, MockReservationsRepository repo, {Session? session}) async {
  useSurface(tester, const Size(1200, 3200));
  await tester.pumpWidget(resTestApp(child: const ReservationSettingsScreen(), repo: repo, session: session));
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await settle(tester);
}

/// Taps the switch inside a toggle row.
Future<void> _toggle(WidgetTester tester, Key key) async {
  final sw = find.descendant(of: find.byKey(key), matching: find.byType(Switch));
  await tester.ensureVisible(sw);
  await tester.tap(sw);
  await settle(tester);
}

void main() {
  testWidgets('shows every field of ReservationConfigValue', (tester) async {
    await _pump(tester, demoReservations());

    for (final key in [
      'rset-enabled',
      'rset-online',
      'rset-slotMinutes',
      'rset-durationMinutes',
      'rset-holdMinutes',
      'rset-autoNoShowAfterMinutes',
      'rset-reserveTableBeforeMinutes',
      'rset-protectForWalkInMinutes',
      'rset-lastBookingBeforeCloseMinutes',
      'rset-maxPartyOnline',
      'rset-maxDaysAhead',
      'rset-depositFromParty',
      'rset-depositPerPerson',
      'rset-reminderHoursBefore',
      'rset-freeCancelHoursBefore',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    // Opening hours: one row per weekday with the default 18:00 to 01:00.
    for (var day = 0; day < 7; day++) {
      expect(find.byKey(ValueKey('rset-hours-on-$day')), findsOneWidget);
    }
    expect(find.text('Opens 18:00'), findsNWidgets(7));
    expect(find.text('Closes 01:00'), findsNWidgets(7));
    expect(find.text('next day'), findsNWidgets(7));
    expect(tester.widget<TextField>(fieldIn(const ValueKey('rset-holdMinutes'))).controller!.text, '15');
    expect(tester.widget<TextField>(fieldIn(const ValueKey('rset-depositPerPerson'))).controller!.text, '250');
  });

  testWidgets('saves toggles, numbers and opening hours', (tester) async {
    final repo = demoReservations();
    await _pump(tester, repo);

    await _toggle(tester, const ValueKey('rset-enabled'));
    await tester.enterText(fieldIn(const ValueKey('rset-holdMinutes')), '20');
    await tester.enterText(fieldIn(const ValueKey('rset-maxPartyOnline')), '12');
    await tester.pump();
    // Close Monday.
    await _tap(tester, const ValueKey('rset-hours-on-1'));
    expect(find.byKey(const ValueKey('rset-hours-open-1')), findsNothing);

    await _tap(tester, const ValueKey('rset-save'));

    final saved = repo.lastSavedConfig!;
    expect(saved.enabled, isFalse);
    expect(saved.holdMinutes, 20);
    expect(saved.maxPartyOnline, 12);
    expect(saved.openingHours.length, 6);
    expect(saved.openingHours.any((h) => h.day == 1), isFalse);
    expect(find.text('Reservation settings saved.'), findsOneWidget);
  });

  testWidgets('numbers are range checked and nothing is saved', (tester) async {
    final repo = demoReservations();
    await _pump(tester, repo);

    await tester.enterText(fieldIn(const ValueKey('rset-durationMinutes')), '10');
    await tester.enterText(fieldIn(const ValueKey('rset-maxDaysAhead')), 'abc');
    await tester.pump();
    await _tap(tester, const ValueKey('rset-save'));

    expect(find.text('Enter a number from 30 to 360'), findsOneWidget);
    expect(find.text('Enter a number from 1 to 365'), findsOneWidget);
    expect(repo.lastSavedConfig, isNull);
  });

  testWidgets('auto no-show must be 0 or at least the hold time', (tester) async {
    final repo = demoReservations();
    await _pump(tester, repo);

    await tester.enterText(fieldIn(const ValueKey('rset-holdMinutes')), '30');
    await tester.enterText(fieldIn(const ValueKey('rset-autoNoShowAfterMinutes')), '20');
    await tester.pump();
    await _tap(tester, const ValueKey('rset-save'));
    expect(find.text('Enter 0 to turn it off, or at least the hold time'), findsOneWidget);
    expect(repo.lastSavedConfig, isNull);

    await tester.enterText(fieldIn(const ValueKey('rset-autoNoShowAfterMinutes')), '0');
    await tester.pump();
    await _tap(tester, const ValueKey('rset-save'));
    expect(repo.lastSavedConfig!.autoNoShowAfterMinutes, 0);
  });

  testWidgets('view-only access cannot save', (tester) async {
    await _pump(
      tester,
      demoReservations(),
      session: resSession(permissions: {Perm.adminSettings: grant(AccessLevel.view)}),
    );
    expect(buttonEnabled(tester, const ValueKey('rset-save')), isFalse);
  });

  testWidgets('without admin.settings the page says so', (tester) async {
    await _pump(
      tester,
      demoReservations(),
      session: resSession(permissions: {Perm.reservations: grant(AccessLevel.edit)}),
    );
    expect(find.text('You can’t see reservation settings.'), findsOneWidget);
  });

  test('the settings nav entry is gated by admin.settings', () {
    final item = navItems.firstWhere((i) => i.id == 'reservation-settings');
    expect(item.route, '/settings/reservations');
    expect(item.permission, Perm.adminSettings);
    expect(item.section, 'settings');
    expect(item.area, 'guests');
    expect(navItemForPath('/settings/reservations')?.id, 'reservation-settings');
  });
}
