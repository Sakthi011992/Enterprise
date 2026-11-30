import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/queue/data/public_queue_repository.dart';
import 'package:pos_billing/features/queue/presentation/public/public_controllers.dart';
import 'package:pos_billing/features/queue/presentation/public/public_join_screen.dart';
import 'package:pos_billing/features/queue/presentation/public/public_status_screen.dart';
import 'package:pos_billing/features/queue/presentation/public/public_validation.dart';

import 'queue_test_utils.dart';

List<Override> _overrides(PublicQueueRepository repo) => [
      publicQueueRepositoryProvider.overrideWithValue(repo),
      publicStatusPollProvider.overrideWithValue(null),
    ];

Future<void> _pumpJoin(
  WidgetTester tester,
  PublicQueueRepository repo, {
  String code = 'PB01',
  List<String>? joined,
  List<String>? opened,
}) =>
    pumpQueue(
      tester,
      QueueJoinScreen(
        outletCode: code,
        onJoined: (_, token) => joined?.add(token),
        onOpenStatus: (_, token) => opened?.add(token),
      ),
      overrides: _overrides(repo),
    );

Future<void> _fillValid(WidgetTester tester, {String phone = '98765 43210'}) async {
  await tester.enterText(fieldIn(const Key('queue-public-name')), 'Deepa');
  await tester.enterText(fieldIn(const Key('queue-public-phone')), phone);
  await tester.tap(find.byKey(const Key('queue-public-consent')));
  await tester.pump();
}

Future<void> _tapJoin(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('queue-public-join')));
  await tester.pump();
  await tester.pump();
}

bool _joinEnabled(WidgetTester tester) {
  final button = tester.widget<FilledButton>(
    find.descendant(of: find.byKey(const Key('queue-public-join')), matching: find.byType(FilledButton)),
  );
  return button.onPressed != null;
}

PublicQueueEntry _entry(PublicQueueStatus status, {DateTime? graceUntil}) => PublicQueueEntry(
      outletName: 'Pegs & Bottles',
      token: 'W-014',
      status: status,
      position: status == PublicQueueStatus.waiting || status == PublicQueueStatus.onHold ? 3 : null,
      etaMinutes: status == PublicQueueStatus.waiting ? 25 : null,
      graceUntil: graceUntil,
    );

Future<void> _pumpStatus(
  WidgetTester tester,
  PublicQueueRepository repo, {
  String token = 'mock-token',
}) async {
  await pumpQueue(tester, QueueStatusScreen(publicToken: token), overrides: _overrides(repo));
}

/// Fails every status call while [error] is set.
class _FlakyRepo extends MockPublicQueueRepository {
  _FlakyRepo({super.seed});
  Object? error;

  @override
  Future<PublicQueueEntry> entry(String publicToken) async {
    final e = error;
    if (e != null) throw e;
    return super.entry(publicToken);
  }
}

void main() {
  group('join page', () {
    testWidgets('open: shows the form with outlet, areas and the quoted wait', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository());
      expect(find.text('Pegs & Bottles'), findsOneWidget);
      expect(find.text('Join the queue at Pegs & Bottles'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-name')), findsOneWidget);
      expect(find.byKey(const Key('queue-public-phone')), findsOneWidget);
      expect(find.byKey(const Key('queue-public-area')), findsOneWidget);
      expect(find.text('Wait for your party size is about 25 min'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-paused')), findsNothing);
    });

    testWidgets('paused: shows the paused page and no form', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository(), code: 'PAUSED');
      expect(find.text('The queue is paused, please ask the host'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-paused')), findsOneWidget);
      expect(find.byKey(const Key('queue-public-name')), findsNothing);
      expect(find.byKey(const Key('queue-public-join')), findsNothing);
    });

    testWidgets('self-join off: shows the ask-the-host page and no form', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository(), code: 'OFF');
      expect(find.byKey(const Key('queue-public-self-join-off')), findsOneWidget);
      expect(find.text('Please ask the host to add you to the queue.'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-join')), findsNothing);
    });

    testWidgets('empty form shows the three errors and keeps Join disabled', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository());
      expect(_joinEnabled(tester), isTrue);
      await _tapJoin(tester);

      expect(find.text('Fix 3 things to join the queue'), findsOneWidget);
      // Once in the summary, once under the field.
      expect(find.text('Enter your name (first name is enough)'), findsNWidgets(2));
      expect(find.text('Enter a 10-digit mobile number'), findsNWidgets(2));
      // The consent error is in the summary and the row turns red.
      expect(find.text('WhatsApp consent is needed to send updates'), findsOneWidget);
      expect(_joinEnabled(tester), isFalse);
    });

    testWidgets('8 digits entered gets the count in the message', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository());
      await tester.enterText(fieldIn(const Key('queue-public-phone')), '98765 432');
      await _tapJoin(tester);
      expect(find.text('Enter a 10-digit mobile number (8 digits entered)'), findsNWidgets(2));
    });

    testWidgets('fixing every error enables Join and sends the form', (tester) async {
      final joined = <String>[];
      await _pumpJoin(tester, MockPublicQueueRepository(), joined: joined);
      await _tapJoin(tester);
      expect(_joinEnabled(tester), isFalse);

      await _fillValid(tester);
      expect(find.byKey(const Key('queue-public-errors')), findsNothing);
      expect(_joinEnabled(tester), isTrue);

      await _tapJoin(tester);
      expect(joined, ['mock-1']);
    });

    testWidgets('+91 prefix and spaces are accepted', (tester) async {
      final joined = <String>[];
      await _pumpJoin(tester, MockPublicQueueRepository(), joined: joined);
      await _fillValid(tester, phone: '+91 98765 43210');
      await _tapJoin(tester);
      expect(joined, hasLength(1));
    });

    testWidgets('6+ opens a stepper from 6 to 30', (tester) async {
      await _pumpJoin(tester, MockPublicQueueRepository());
      expect(find.byKey(const Key('queue-public-party-count')), findsNothing);
      await tester.tap(find.byKey(const Key('queue-public-party-6plus')));
      await tester.pump();
      expect(find.text('6 guests'), findsOneWidget);
      await tester.tap(find.byKey(const Key('queue-public-party-plus')));
      await tester.pump();
      expect(find.text('7 guests'), findsOneWidget);
      await tester.tap(find.byKey(const Key('queue-public-party-minus')));
      await tester.pump();
      expect(find.text('6 guests'), findsOneWidget);
    });

    testWidgets('ALREADY_IN_QUEUE links to the existing status page', (tester) async {
      final opened = <String>[];
      final joined = <String>[];
      await _pumpJoin(tester, MockPublicQueueRepository(), opened: opened, joined: joined);
      await _fillValid(tester, phone: '9999999999');
      await _tapJoin(tester);

      expect(joined, isEmpty);
      expect(find.text('This number is already in the queue today.'), findsOneWidget);
      await tester.tap(find.text('View your status'));
      await tester.pump();
      expect(opened, ['mock-token']);
    });
  });

  group('status page', () {
    testWidgets('waiting: token, position and ETA', (tester) async {
      await _pumpStatus(tester, MockPublicQueueRepository(seed: _entry(PublicQueueStatus.waiting)));
      expect(find.text('Pegs & Bottles'), findsOneWidget);
      expect(find.text('W-014'), findsOneWidget);
      expect(find.text('You are number 3 in line'), findsOneWidget);
      expect(find.text('about 25 min'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-leave')), findsOneWidget);
    });

    testWidgets('on hold: shows the hold badge and no ETA', (tester) async {
      await _pumpStatus(tester, MockPublicQueueRepository(seed: _entry(PublicQueueStatus.onHold)));
      expect(find.byKey(const Key('queue-public-on-hold')), findsOneWidget);
      expect(find.text('Your spot is on hold. Please check with the host.'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-eta')), findsNothing);
      expect(find.byKey(const Key('queue-public-leave')), findsOneWidget);
    });

    testWidgets('called: table ready message with the grace time', (tester) async {
      await _pumpStatus(
        tester,
        MockPublicQueueRepository(seed: _entry(PublicQueueStatus.called, graceUntil: DateTime(2026, 11, 30, 21, 54))),
      );
      expect(find.byKey(const Key('queue-public-called')), findsOneWidget);
      expect(find.text('Your table is ready'), findsOneWidget);
      expect(find.text('Your table is ready. Please come to the host desk.'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-grace')), findsOneWidget);
      expect(find.textContaining('We will hold your table until'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-leave')), findsOneWidget);
    });

    testWidgets('called without a grace time hides the grace line', (tester) async {
      await _pumpStatus(tester, MockPublicQueueRepository(seed: _entry(PublicQueueStatus.called)));
      expect(find.byKey(const Key('queue-public-grace')), findsNothing);
    });

    for (final (status, key, title) in [
      (PublicQueueStatus.seated, 'queue-public-seated', 'You are seated'),
      (PublicQueueStatus.cancelled, 'queue-public-cancelled', 'You left the queue'),
      (PublicQueueStatus.noShow, 'queue-public-no-show', 'Your token has expired'),
    ]) {
      testWidgets('${status.name}: end state without a Leave button', (tester) async {
        await _pumpStatus(tester, MockPublicQueueRepository(seed: _entry(status)));
        expect(find.byKey(Key(key)), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(find.text('W-014'), findsOneWidget);
        expect(find.byKey(const Key('queue-public-leave')), findsNothing);
      });
    }

    testWidgets('Leave queue asks first, then cancels', (tester) async {
      await _pumpStatus(tester, MockPublicQueueRepository(seed: _entry(PublicQueueStatus.waiting)));

      await tester.tap(find.byKey(const Key('queue-public-leave')));
      await tester.pumpAndSettle();
      expect(find.text('Leave the queue?'), findsOneWidget);

      // Stay keeps the entry.
      await tester.tap(find.byKey(const Key('queue-public-leave-stay')));
      await tester.pumpAndSettle();
      expect(find.text('Leave the queue?'), findsNothing);
      expect(find.byKey(const Key('queue-public-position')), findsOneWidget);

      await tester.tap(find.byKey(const Key('queue-public-leave')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('queue-public-leave-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('queue-public-cancelled')), findsOneWidget);
      expect(find.byKey(const Key('queue-public-leave')), findsNothing);
    });

    testWidgets('unknown token shows the not-found page', (tester) async {
      await _pumpStatus(tester, MockPublicQueueRepository(), token: 'nope');
      expect(find.byKey(const Key('queue-public-not-found')), findsOneWidget);
      expect(find.text("We couldn't find this token"), findsOneWidget);
    });

    testWidgets('keeps the last data while offline', (tester) async {
      final repo = _FlakyRepo(seed: _entry(PublicQueueStatus.waiting));
      await _pumpStatus(tester, repo);
      expect(find.text('W-014'), findsOneWidget);

      repo.error = const ApiError(status: 0, message: 'offline');
      final container = ProviderScope.containerOf(tester.element(find.byType(QueueStatusScreen)));
      await container.read(publicStatusControllerProvider('mock-token').notifier).refresh();
      await tester.pump();
      expect(find.text('W-014'), findsOneWidget);
      expect(find.byKey(const Key('queue-public-reconnecting')), findsOneWidget);
    });

    testWidgets('polls and picks up a status change', (tester) async {
      final repo = MockPublicQueueRepository(seed: _entry(PublicQueueStatus.waiting));
      await pumpQueue(
        tester,
        const QueueStatusScreen(publicToken: 'mock-token'),
        overrides: [
          publicQueueRepositoryProvider.overrideWithValue(repo),
          publicStatusPollProvider.overrideWithValue(const Duration(seconds: 5)),
        ],
      );
      expect(find.byKey(const Key('queue-public-position')), findsOneWidget);

      repo.setEntry('mock-token', _entry(PublicQueueStatus.called));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.byKey(const Key('queue-public-called')), findsOneWidget);

      // Dispose the page so the poll timer stops.
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  });

  group('validation rules', () {
    test('phoneDigits drops prefixes and punctuation', () {
      expect(phoneDigits('+91 98765-43210'), '9876543210');
      expect(phoneDigits('098765 43210'), '9876543210');
      expect(phoneDigits('98765 432'), '98765432');
      expect(isValidMobile('98765 43210'), isTrue);
      expect(isValidMobile('98765 432'), isFalse);
    });

    test('joinProblems lists every failing field', () {
      expect(
        joinProblems(name: ' ', phone: '98765432', partySize: 2, consent: false),
        [JoinProblem.name, JoinProblem.phone, JoinProblem.consent],
      );
      expect(joinProblems(name: 'Deepa', phone: '9876543210', partySize: 2, consent: true), isEmpty);
      expect(joinProblems(name: 'Deepa', phone: '9876543210', partySize: 31, consent: true), [JoinProblem.party]);
    });

    test('partyGroup follows PLAN D-2', () {
      expect(partyGroup(1), 'A');
      expect(partyGroup(2), 'A');
      expect(partyGroup(3), 'B');
      expect(partyGroup(4), 'B');
      expect(partyGroup(5), 'C');
      expect(partyGroup(12), 'C');
    });
  });

  test('PublicQueueEntry.fromJson reads the status page shape', () {
    final e = PublicQueueEntry.fromJson({
      'outletName': 'Pegs & Bottles',
      'token': 'W-014',
      'status': 'CALLED',
      'position': null,
      'etaMinutes': null,
      'calledAt': '2026-11-30T16:00:00.000Z',
      'graceUntil': '2026-11-30T16:10:00.000Z',
    });
    expect(e.status, PublicQueueStatus.called);
    expect(e.active, isTrue);
    expect(e.graceUntil, isNotNull);
    expect(parsePublicQueueStatus('NO_SHOW'), PublicQueueStatus.noShow);
  });
}
