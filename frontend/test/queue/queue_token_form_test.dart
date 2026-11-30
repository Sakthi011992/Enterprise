import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/queue/data/mock_queue_repository.dart';
import 'package:pos_billing/features/queue/presentation/new_token_screen.dart';

import 'queue_test_helpers.dart';

Finder field(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

bool createEnabled(WidgetTester tester) =>
    tester.widget<AppButton>(find.byKey(const ValueKey('queue-create'))).onPressed != null;

bool paperEnabled(WidgetTester tester) =>
    tester.widget<AppButton>(find.byKey(const ValueKey('queue-paper'))).onPressed != null;

Future<void> pumpForm(WidgetTester tester, MockQueueRepository repo) async {
  useSurface(tester, const Size(1200, 1600));
  await tester.pumpWidget(queueTestApp(
    repo: repo,
    child: const Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: SizedBox(width: 380, child: QueueTokenPanel()),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a fresh form is quiet and Create token is disabled', (tester) async {
    await pumpForm(tester, demoQueue());
    expect(find.text('New walk-in token'), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-errors')), findsNothing);
    expect(createEnabled(tester), isFalse);
    // Print paper token needs a name as well.
    expect(paperEnabled(tester), isFalse);
    // Group A, two parties already waiting there (W-010 and W-012).
    expect(tester.widget<Text>(find.byKey(const ValueKey('queue-ahead'))).data, 'Group A · 2 parties ahead');
  });

  testWidgets('empty name, 8 digits and no consent show the three errors', (tester) async {
    await pumpForm(tester, demoQueue());
    await tester.enterText(field('queue-phone'), '+91 98765 432');
    await tester.pump();
    await tapKey(tester, 'queue-consent'); // untick (it starts ticked)

    expect(find.text('Fix 3 things to create the token'), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-error-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-error-phone')), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-error-consent')), findsOneWidget);
    expect(find.text('Guest name is required'), findsOneWidget);
    expect(find.text('Mobile number is not valid'), findsOneWidget);
    expect(find.text('WhatsApp consent is needed to send updates'), findsOneWidget);
    expect(find.text('Enter the guest’s name (first name is enough)'), findsOneWidget);
    expect(find.text('Enter a 10-digit mobile number (8 digits entered)'), findsOneWidget);
    expect(find.text('Create token'), findsOneWidget);
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('fixing the errors enables Create and sends the token', (tester) async {
    final repo = demoQueue();
    await pumpForm(tester, repo);
    await tester.enterText(field('queue-name'), 'Priya');
    await tester.enterText(field('queue-phone'), '98765 43210');
    await tester.pump();
    expect(find.byKey(const ValueKey('queue-errors')), findsNothing);
    expect(find.text('Create & send WhatsApp'), findsOneWidget);
    expect(createEnabled(tester), isTrue);

    await tapKey(tester, 'queue-create');

    final sent = repo.lastCreate!;
    expect(sent.guestName, 'Priya');
    expect(sent.phone, '98765 43210');
    expect(sent.partySize, 2);
    expect(sent.whatsappConsent, isTrue);
    expect(sent.areaId, isNull);
    expect(find.text('Token W-014 · position 3 · about 30 min'), findsOneWidget);
    // The form is empty again.
    expect(tester.widget<TextField>(field('queue-name')).controller!.text, isEmpty);
  });

  testWidgets('6+ asks for the exact party size', (tester) async {
    final repo = demoQueue();
    await pumpForm(tester, repo);
    await tester.enterText(field('queue-name'), 'Group');
    await tester.enterText(field('queue-phone'), '9876543210');
    await tapKey(tester, 'party-pill-6');
    expect(find.byKey(const ValueKey('queue-party-big')), findsOneWidget);
    await tester.enterText(field('queue-party-big'), '9');
    await tester.pump();
    await tapKey(tester, 'queue-create');
    expect(repo.lastCreate!.partySize, 9);
  });

  testWidgets('a party size above 30 is refused', (tester) async {
    await pumpForm(tester, demoQueue());
    await tester.enterText(field('queue-name'), 'Group');
    await tester.enterText(field('queue-phone'), '9876543210');
    await tapKey(tester, 'party-pill-6');
    await tester.enterText(field('queue-party-big'), '31');
    await tester.pump();
    expect(find.text('Enter a party size from 1 to 30'), findsWidgets);
    expect(createEnabled(tester), isFalse);
  });

  testWidgets('Print paper token works without consent: no phone is sent', (tester) async {
    final repo = demoQueue();
    await pumpForm(tester, repo);
    await tester.enterText(field('queue-name'), 'Walk Guest');
    await tapKey(tester, 'queue-consent'); // untick
    // No number and no consent is a valid paper token.
    expect(find.byKey(const ValueKey('queue-errors')), findsNothing);
    expect(createEnabled(tester), isTrue);
    expect(paperEnabled(tester), isTrue);

    await tapKey(tester, 'queue-paper');

    final sent = repo.lastCreate!;
    expect(sent.phone, isNull);
    expect(sent.whatsappConsent, isFalse);
    expect(repo.lastPrintedId, 'q-new14');
    expect(find.text('Paper token W-014 sent to the printer.'), findsOneWidget);
  });

  testWidgets('Print paper token drops a typed number when consent is unticked', (tester) async {
    final repo = demoQueue();
    await pumpForm(tester, repo);
    await tester.enterText(field('queue-name'), 'Walk Guest');
    await tester.enterText(field('queue-phone'), '9876543210');
    await tapKey(tester, 'queue-consent');
    // Number without consent is an error for Create, but paper still prints.
    expect(createEnabled(tester), isFalse);
    expect(paperEnabled(tester), isTrue);
    await tapKey(tester, 'queue-paper');
    expect(repo.lastCreate!.phone, isNull);
    expect(repo.lastPrintedId, isNotNull);
  });

  testWidgets('a server error is shown in the form and keeps the input', (tester) async {
    final repo = demoQueue();
    await pumpForm(tester, repo);
    await tester.enterText(field('queue-name'), 'Priya');
    await tester.enterText(field('queue-phone'), '9876543210');
    await tester.pump(); // rebuild so Create is enabled before it is tapped
    expect(createEnabled(tester), isTrue);
    repo.failNext = StateError('boom');
    await tapKey(tester, 'queue-create');
    expect(find.byKey(const ValueKey('queue-server-error')), findsOneWidget);
    expect(tester.widget<TextField>(field('queue-name')).controller!.text, 'Priya');
  });

  testWidgets('phone layout: full-screen form with both buttons in the bottom bar', (tester) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(queueTestApp(repo: demoQueue(), child: const NewTokenScreen()));
    await tester.pumpAndSettle();
    expect(find.text('New walk-in token'), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-paper')), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-create')), findsOneWidget);
    await tester.enterText(field('queue-phone'), '+91 98765 432');
    await tester.pump();
    // Consent starts ticked, so only two things are wrong until it is unticked.
    expect(find.text('Fix 2 things to create the token'), findsOneWidget);
    await tapKey(tester, 'queue-consent');
    expect(find.text('Fix 3 things to create the token'), findsOneWidget);
    expect(createEnabled(tester), isFalse);
  });
}
