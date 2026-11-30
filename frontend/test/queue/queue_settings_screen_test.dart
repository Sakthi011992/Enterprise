import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/queue/data/mock_queue_repository.dart';
import 'package:pos_billing/features/queue/presentation/queue_settings_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'queue_test_helpers.dart';

Finder field(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

Future<void> pumpSettings(
  WidgetTester tester,
  MockQueueRepository repo, {
  Session? session,
}) async {
  useSurface(tester, const Size(1200, 1800));
  await tester.pumpWidget(queueTestApp(repo: repo, session: session, child: const QueueSettingsScreen()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows every field of the queue config', (tester) async {
    await pumpSettings(tester, demoQueue());
    for (final key in [
      'set-enabled',
      'set-paused',
      'set-self-join',
      'set-grace',
      'set-auto-no-show',
      'set-per-party',
      'set-fill',
      'set-whatsapp',
      'set-sms',
      'set-locale',
      'set-lang-en',
      'set-lang-ta',
      'set-lang-hi',
      'set-promo-1',
      'set-promo-2',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    expect(tester.widget<TextField>(field('set-grace')).controller!.text, '10');
    expect(tester.widget<TextField>(field('set-auto-no-show')).controller!.text, '20');
    expect(tester.widget<TextField>(field('set-per-party')).controller!.text, '8');
    expect(tester.widget<TextField>(field('set-fill')).controller!.text, '0.5');
    expect(tester.widget<TextField>(field('set-promo-1')).controller!.text, 'Happy hour at the bar until 8 pm');
  });

  testWidgets('saves the edited values as the full config', (tester) async {
    final repo = demoQueue();
    await pumpSettings(tester, repo);
    await tester.enterText(field('set-grace'), '12');
    await tester.enterText(field('set-auto-no-show'), '24');
    await tester.ensureVisible(find.byKey(const ValueKey('set-self-join')));
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('set-self-join')), matching: find.byType(Switch)));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('set-save')));
    await tester.tap(find.byKey(const ValueKey('set-save')));
    await tester.pumpAndSettle();

    expect(repo.log, contains('save-config'));
    final saved = await repo.config();
    expect(saved.graceMinutes, 12);
    expect(saved.autoNoShowAfterMinutes, 24);
    expect(saved.selfJoin, isTrue);
    expect(find.text('Queue settings saved.'), findsOneWidget);
  });

  testWidgets('rejects values outside the allowed ranges', (tester) async {
    final repo = demoQueue();
    await pumpSettings(tester, repo);
    await tester.enterText(field('set-grace'), '0');
    await tester.enterText(field('set-per-party'), '90');
    await tester.enterText(field('set-fill'), '2');
    // Grace is 0 here, so only "0 or a number" matters for auto; keep it valid.
    await tester.ensureVisible(find.byKey(const ValueKey('set-save')));
    await tester.tap(find.byKey(const ValueKey('set-save')));
    await tester.pumpAndSettle();
    expect(repo.log, isNot(contains('save-config')));
    expect(find.text('Enter a number from 1 to 60'), findsNWidgets(2));
    expect(find.text('Enter a number from 0.1 to 1'), findsOneWidget);
  });

  testWidgets('auto no-show must be 0 or at least the grace period', (tester) async {
    final repo = demoQueue();
    await pumpSettings(tester, repo);
    await tester.enterText(field('set-grace'), '15');
    await tester.enterText(field('set-auto-no-show'), '10');
    await tester.ensureVisible(find.byKey(const ValueKey('set-save')));
    await tester.tap(find.byKey(const ValueKey('set-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter 0 to turn it off, or at least the grace period'), findsOneWidget);
    expect(repo.log, isNot(contains('save-config')));

    await tester.enterText(field('set-auto-no-show'), '0');
    await tester.tap(find.byKey(const ValueKey('set-save')));
    await tester.pumpAndSettle();
    expect(repo.log, contains('save-config'));
  });

  testWidgets('without EDIT the form is read-only', (tester) async {
    await pumpSettings(
      tester,
      demoQueue(),
      session: queueSession(permissions: {
        Perm.guestsQueue: grant(AccessLevel.view),
        Perm.adminSettings: grant(AccessLevel.view),
      }),
    );
    expect(
      tester.widget<Switch>(find.descendant(of: find.byKey(const ValueKey('set-enabled')), matching: find.byType(Switch))).onChanged,
      isNull,
    );
  });

  testWidgets('without admin.settings the page is blocked', (tester) async {
    await pumpSettings(
      tester,
      demoQueue(),
      session: queueSession(permissions: {Perm.guestsQueue: grant(AccessLevel.edit)}),
    );
    expect(find.text('You can’t see queue settings.'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-grace')), findsNothing);
  });
}
