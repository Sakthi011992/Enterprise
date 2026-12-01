import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/features/reservations/data/public_booking_repository.dart';
import 'package:pos_billing/features/reservations/presentation/public/public_booking_controllers.dart';
import 'package:pos_billing/features/reservations/presentation/public/public_booking_screen.dart';
import 'package:pos_billing/features/reservations/presentation/public/public_booking_status_screen.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../ui/test_harness.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  PublicBookingRepository repo,
) async {
  tester.view.physicalSize = const Size(480, 2800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      publicBookingRepositoryProvider.overrideWithValue(repo),
      publicBookingStatusPollProvider.overrideWithValue(null),
    ],
    child: TokenTheme(
      tokens: testTokens.light,
      child: MaterialApp(
        theme: AppTheme.from(testTokens.light, Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  ));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await _settle(tester);
}

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Future<void> _fill(WidgetTester tester, {String phone = '98765 43210', bool consent = true}) async {
  await tester.enterText(_field('res-pub-name'), 'Deepa');
  await tester.enterText(_field('res-pub-phone'), phone);
  await tester.pump();
  if (consent) await _tap(tester, const Key('res-pub-consent'));
}

bool _enabled(WidgetTester tester, String key) {
  final button = tester.widget<FilledButton>(
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(FilledButton)),
  );
  return button.onPressed != null;
}

Future<void> _pickParty(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.byKey(const Key('res-pub-party')));
  await tester.tap(find.byKey(const Key('res-pub-party')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await _settle(tester);
}

void main() {
  group('booking page', () {
    testWidgets('shows the outlet, the controls and a slot grid with full times struck out', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), MockPublicBookingRepository());

      expect(find.text('Pegs & Bottles'), findsOneWidget);
      expect(find.text('Book a table'), findsOneWidget);
      expect(find.byKey(const Key('res-pub-date')), findsOneWidget);
      expect(find.byKey(const Key('res-pub-party')), findsOneWidget);
      expect(find.byKey(const Key('res-pub-area')), findsOneWidget);
      expect(find.byKey(const Key('res-pub-slot-1900')), findsOneWidget);
      // 7:30 pm and 9:00 pm are full in the mock.
      for (final full in ['7:30 pm', '9:00 pm']) {
        final text = tester.widget<Text>(find.text(full));
        expect(text.style?.decoration, TextDecoration.lineThrough, reason: full);
      }
      final free = tester.widget<Text>(find.text('7:00 pm'));
      expect(free.style?.decoration, isNot(TextDecoration.lineThrough));
      expect(find.text('Request booking'), findsOneWidget);
      // No deposit at a party of 2.
      expect(find.byKey(const Key('res-pub-deposit-note')), findsNothing);
      expect(find.text('Groups of more than 10: please call us for packages.'), findsOneWidget);
    });

    testWidgets('a full slot cannot be chosen', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), MockPublicBookingRepository());
      await _fill(tester);
      await tester.tap(find.byKey(const Key('res-pub-slot-1930')));
      await _tap(tester, const Key('res-pub-book'));
      // Still asks for a time.
      expect(find.text('Pick a time'), findsWidgets);
    });

    testWidgets('an untouched form lists what to fix, then Request booking stays off', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), MockPublicBookingRepository());
      expect(_enabled(tester, 'res-pub-book'), isTrue);
      await _tap(tester, const Key('res-pub-book'));

      expect(find.byKey(const Key('res-pub-errors')), findsOneWidget);
      expect(find.text('Fix 4 things to request your booking'), findsOneWidget);
      expect(find.text('Enter your name (first name is enough)'), findsWidgets);
      expect(find.text('Enter a 10-digit mobile number'), findsWidgets);
      expect(find.text('Please agree to get your booking on WhatsApp'), findsWidgets);
      expect(_enabled(tester, 'res-pub-book'), isFalse);
    });

    testWidgets('a short number is refused', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), MockPublicBookingRepository());
      await _fill(tester, phone: '98765 4321');
      await _tap(tester, const Key('res-pub-slot-2000'));
      await _tap(tester, const Key('res-pub-book'));
      expect(find.text('Enter a 10-digit mobile number'), findsWidgets);
      expect(find.text('Fix 1 thing to request your booking'), findsOneWidget);
    });

    testWidgets('a valid request books the table and opens the status page', (tester) async {
      final repo = MockPublicBookingRepository();
      final opened = <String>[];
      await _pump(
        tester,
        PublicBookingScreen(outletCode: 'PB01', onBooked: (_, token) => opened.add(token)),
        repo,
      );
      await _fill(tester);
      await _tap(tester, const Key('res-pub-slot-2000'));
      await _tap(tester, const Key('res-pub-book'));

      expect(opened, hasLength(1));
      final booked = await repo.booking(opened.single);
      expect(booked.guestName, 'Deepa');
      expect(booked.partySize, 2);
      expect(booked.startAt.hour, 20);
      expect(booked.status, PublicBookingStatus.unconfirmed);
    });

    testWidgets('a big party shows the deposit as payable at the venue', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), MockPublicBookingRepository());
      await _pickParty(tester, '6 people');

      expect(
        find.text('A deposit of ₹1,500 is payable at the venue. It is taken off your bill.'),
        findsOneWidget,
      );
      expect(find.text('Free cancellation up to 4 hours before.'), findsOneWidget);
    });

    testWidgets('a slot taken meanwhile (409) shows a message and clears the choice', (tester) async {
      final repo = MockPublicBookingRepository();
      final opened = <String>[];
      await _pump(
        tester,
        PublicBookingScreen(outletCode: 'PB01', onBooked: (_, token) => opened.add(token)),
        repo,
      );
      await _fill(tester, phone: '9999999999');
      await _tap(tester, const Key('res-pub-slot-2000'));
      await _tap(tester, const Key('res-pub-book'));

      expect(opened, isEmpty);
      expect(find.byKey(const Key('res-pub-error')), findsOneWidget);
      expect(find.text('That time was just taken. Please pick another time.'), findsOneWidget);
      // The grid was refreshed and nothing is chosen any more.
      expect(find.byKey(const Key('res-pub-slot-2000')), findsOneWidget);

      await _tap(tester, const Key('res-pub-slot-2030'));
      await _tap(tester, const Key('res-pub-book'));
      expect(opened, hasLength(1));
    });

    testWidgets('online booking off shows the off page and no form', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'OFF'), MockPublicBookingRepository());
      expect(find.byKey(const Key('res-pub-off')), findsOneWidget);
      expect(find.text('Online booking is not available'), findsOneWidget);
      expect(find.byKey(const Key('res-pub-book')), findsNothing);
    });

    testWidgets('a server that refuses with ONLINE_BOOKING_OFF also shows the off page', (tester) async {
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), _FailingRepo(
        const ApiError(status: 403, code: 'ONLINE_BOOKING_OFF', message: 'off'),
      ));
      expect(find.byKey(const Key('res-pub-off')), findsOneWidget);
    });

    testWidgets('too far ahead and party too large show their messages', (tester) async {
      for (final c in [
        ('TOO_FAR_AHEAD', 'That date is too far ahead to book online.'),
        ('PARTY_TOO_LARGE', 'That is too many guests to book online. Please call us.'),
      ]) {
        final repo = _BookFails(ApiError(status: 400, code: c.$1, message: 'x'));
        await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), repo);
        await _fill(tester);
        await _tap(tester, const Key('res-pub-slot-2000'));
        await _tap(tester, const Key('res-pub-book'));
        expect(find.text(c.$2), findsOneWidget, reason: c.$1);
      }
    });

    testWidgets('a load failure offers a retry', (tester) async {
      final repo = _FailingRepo(const ApiError(status: 0, message: 'offline'));
      await _pump(tester, const PublicBookingScreen(outletCode: 'PB01'), repo);
      expect(find.byKey(const Key('res-pub-load-failed')), findsOneWidget);
      expect(find.text('Can’t reach the server. Check the connection.'), findsOneWidget);
      repo.error = null;
      await _tap(tester, const Key('res-pub-retry'));
      expect(find.byKey(const Key('res-pub-book')), findsOneWidget);
    });
  });

  group('status page', () {
    testWidgets('shows the request and its status', (tester) async {
      await _pump(tester, const PublicBookingStatusScreen(publicToken: 'mock-token'), MockPublicBookingRepository());
      expect(find.byKey(const Key('res-pub-status-unconfirmed')), findsOneWidget);
      expect(find.text('Request received'), findsOneWidget);
      expect(find.text('Arjun N'), findsOneWidget);
      expect(find.textContaining('4 people'), findsOneWidget);
      expect(find.textContaining('Rooftop'), findsOneWidget);
      expect(find.byKey(const Key('res-pub-cancel')), findsOneWidget);
    });

    testWidgets('a confirmed booking says so', (tester) async {
      final repo = MockPublicBookingRepository();
      repo.setBooking(
        'mock-token',
        PublicBooking(
          outletName: 'Pegs & Bottles',
          status: PublicBookingStatus.confirmed,
          startAt: DateTime(2026, 11, 28, 20),
          guestName: 'Arjun N',
          partySize: 4,
          depositRequired: '1000.00',
          freeCancelHoursBefore: 4,
        ),
      );
      await _pump(tester, const PublicBookingStatusScreen(publicToken: 'mock-token'), repo);
      expect(find.text('Your table is confirmed'), findsOneWidget);
      expect(find.byKey(const Key('res-pub-deposit-note')), findsOneWidget);
      expect(find.text('Free cancellation up to 4 hours before.'), findsOneWidget);
    });

    testWidgets('cancel asks first, then shows the cancelled state with no button', (tester) async {
      final repo = MockPublicBookingRepository();
      await _pump(tester, const PublicBookingStatusScreen(publicToken: 'mock-token'), repo);

      await _tap(tester, const Key('res-pub-cancel'));
      expect(find.byKey(const Key('res-pub-cancel-dialog')), findsOneWidget);
      await _tap(tester, const Key('res-pub-cancel-keep'));
      expect(find.byKey(const Key('res-pub-status-unconfirmed')), findsOneWidget);

      await _tap(tester, const Key('res-pub-cancel'));
      await _tap(tester, const Key('res-pub-cancel-confirm'));
      expect(find.byKey(const Key('res-pub-status-cancelled')), findsOneWidget);
      expect(find.text('Booking cancelled'), findsOneWidget);
      expect(find.byKey(const Key('res-pub-cancel')), findsNothing);
      expect((await repo.booking('mock-token')).status, PublicBookingStatus.cancelled);
    });

    testWidgets('an unknown token shows the not-found page', (tester) async {
      await _pump(tester, const PublicBookingStatusScreen(publicToken: 'nope'), MockPublicBookingRepository());
      expect(find.byKey(const Key('res-pub-not-found')), findsOneWidget);
    });
  });
}

/// Every call throws [error] until it is set to null.
class _FailingRepo extends MockPublicBookingRepository {
  _FailingRepo(this.error);

  ApiError? error;

  @override
  Future<PublicBookingInfo> info(
    String outletCode, {
    required String date,
    required int partySize,
    String? areaId,
  }) async {
    final e = error;
    if (e != null) throw e;
    return super.info(outletCode, date: date, partySize: partySize, areaId: areaId);
  }
}

/// Loading works; booking throws [error].
class _BookFails extends MockPublicBookingRepository {
  _BookFails(this.error);

  final ApiError error;

  @override
  Future<PublicBookingResult> book(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    required DateTime startAt,
    String? areaId,
    String? occasion,
  }) async =>
      throw error;
}
