import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/monitoring/data/mock_monitoring_repository.dart';
import 'package:pos_billing/features/monitoring/data/monitoring_models.dart';
import 'package:pos_billing/features/monitoring/presentation/monitoring_screen.dart';
import 'package:pos_billing/features/monitoring/presentation/session_approval_dialog.dart';
import 'package:pos_billing/features/monitoring/presentation/support_session_strip.dart';

import '../entitlements/saas_test_helpers.dart';

Future<MockMonitoringRepository> _pump(
  WidgetTester tester, {
  Session? session,
  MockMonitoringRepository? repo,
  SavedFiles? saved,
}) async {
  saasSurface(tester);
  final r = repo ?? MockMonitoringRepository(clock: () => saasNow);
  await tester.pumpWidget(saasTestApp(
    session: session,
    monitoring: r,
    saved: saved,
    child: const MonitoringScreen(),
  ));
  await saasLoad(tester);
  return r;
}

SupportSessionRow _requested() => const SupportSessionRow(
      id: 's1',
      status: SessionStatuses.requested,
      reason: 'Printer queue stuck on POS terminal 1',
      scope: ['LOGS', 'ACTIONS'],
      minutes: 30,
      deviceName: 'POS terminal 1',
      requestedBy: 'Asha (support)',
    );

void main() {
  group('monitoring screen', () {
    testWidgets('shows the consent cards, health tiles, issues and checks', (tester) async {
      await _pump(tester);
      for (final level in ['OFF', 'ERRORS_ONLY', 'STANDARD', 'FULL_DIAGNOSTIC', 'LIVE']) {
        expect(find.byKey(ValueKey('mon-level-$level')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('mon-masking-note')), findsOneWidget);
      expect(find.byKey(const ValueKey('mon-tile-printers')), findsOneWidget);
      expect(find.text('1 paper low'), findsOneWidget);
      expect(find.byKey(const ValueKey('mon-issue-i1')), findsOneWidget);
      expect(find.byKey(const ValueKey('mon-issue-i1-RESTART_DEVICE')), findsOneWidget);
      expect(find.byKey(const ValueKey('mon-check-device_heartbeat:rooftop')), findsOneWidget);
      expect(find.text('App version 3.8.2'), findsOneWidget);
      expect(find.text('Level changed to Standard by Admin'), findsOneWidget);
    });

    testWidgets('changing the level sends it and writes the access log', (tester) async {
      final repo = await _pump(tester);
      await tapKey(tester, 'mon-level-OFF');
      expect(repo.calls, ['consent:OFF']);
      expect(repo.consentState.level, 'OFF');
      expect(find.text('Support access updated.'), findsOneWidget);
      expect(find.textContaining('Level changed to OFF'), findsOneWidget);
      await waitToast(tester);
    });

    testWidgets('the live session card is information, not a choice', (tester) async {
      final repo = await _pump(tester);
      await tapKey(tester, 'mon-level-LIVE');
      expect(repo.calls, isEmpty);
    });

    testWidgets('read-only holders cannot change the level or end access', (tester) async {
      final repo = await _pump(tester, session: saasSession(support: AccessLevel.view));
      await tapKey(tester, 'mon-level-OFF');
      expect(repo.calls, isEmpty);
      expect(pressedOf(tester, 'mon-end-all'), isNull);
    });

    testWidgets('End all support access asks first, then ends everything', (tester) async {
      final repo = await _pump(tester);
      repo.sessionRows = [_requested()];
      await tapKey(tester, 'mon-end-all');
      expect(find.text('End all support access?'), findsOneWidget);
      await tester.tap(find.text('End all access'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(repo.calls, ['endAll']);
      expect(repo.consentState.level, 'ERRORS_ONLY');
      expect(repo.sessionRows.single.status, SessionStatuses.ended);
      expect(find.text('All support access ended.'), findsOneWidget);
      await waitToast(tester);
    });

    testWidgets('cancelling the confirmation changes nothing', (tester) async {
      final repo = await _pump(tester);
      await tapKey(tester, 'mon-end-all');
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.calls, isEmpty);
    });

    testWidgets('Raise a ticket needs a subject, then lists the ticket', (tester) async {
      final repo = await _pump(tester);
      await tapKey(tester, 'mon-raise-ticket');
      expect(pressedOf(tester, 'mon-ticket-send'), isNull);
      await typeKey(tester, 'mon-ticket-subject', 'Bar printer keeps failing');
      await typeKey(tester, 'mon-ticket-desc', 'Since 9 pm');
      expect(pressedOf(tester, 'mon-ticket-send'), isNotNull);
      await tapKey(tester, 'mon-ticket-send');
      expect(repo.calls, ['ticket:Bar printer keeps failing']);
      expect(find.text('Ticket #4821 sent to support.'), findsOneWidget);
      expect(find.byKey(const ValueKey('mon-ticket-t1')), findsOneWidget);
      await waitToast(tester);
    });

    testWidgets('a ticket opens with its notes and takes a reply', (tester) async {
      final repo = await _pump(tester);
      await repo.createTicket(subject: 'Screen offline');
      repo.calls.clear();
      await tester.pumpWidget(saasTestApp(monitoring: repo, child: const MonitoringScreen()));
      await saasLoad(tester);
      await tapKey(tester, 'mon-ticket-t1');
      await typeKey(tester, 'mon-note-field', 'It is back now');
      await tapKey(tester, 'mon-note-send');
      expect(repo.calls, ['note:t1:It is back now']);
      expect(find.byKey(const ValueKey('mon-note-n1')), findsOneWidget);
    });

    testWidgets('Download my logs saves a JSON file', (tester) async {
      final saved = SavedFiles();
      await _pump(tester, saved: saved);
      await tapKey(tester, 'mon-download');
      expect(saved.names, ['my-logs.json']);
      final text = String.fromCharCodes(saved.bytes.single);
      expect(text, contains('Lost connection to server'));
      await waitToast(tester);
    });

    testWidgets('issue actions call the repository', (tester) async {
      final repo = await _pump(tester);
      await tapKey(tester, 'mon-issue-i1-RESTART_DEVICE');
      expect(repo.calls, ['issue:i1:RESTART_DEVICE']);
      await waitToast(tester);
    });

    testWidgets('no access without support.manage', (tester) async {
      final repo = await _pump(tester, session: saasSession(support: AccessLevel.none));
      expect(find.byKey(const ValueKey('mon-consent-card')), findsNothing);
      expect(repo.calls, isEmpty);
    });
  });

  group('live session approval', () {
    testWidgets('banner for a request, approve with 60 minutes starts the countdown chip', (tester) async {
      saasSurface(tester);
      final repo = MockMonitoringRepository(clock: () => saasNow)..sessionRows = [_requested()];
      await tester.pumpWidget(saasTestApp(monitoring: repo, child: const Column(children: [SupportSessionStrip()])));
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('sess-chip')), findsNothing);

      await tester.tap(find.text('Review'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('sess-title')), findsOneWidget);
      expect(find.text('Printer queue stuck on POS terminal 1'), findsOneWidget);
      expect(find.textContaining('POS terminal 1 ·'), findsOneWidget);

      await tapKey(tester, 'sess-min-60');
      await tapKey(tester, 'sess-approve');
      expect(repo.calls, ['decide:s1:true:60']);
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-banner')), findsNothing);
      expect(find.text('Support session · 60:00'), findsOneWidget);
    });

    testWidgets('decline sends approve false and shows no chip', (tester) async {
      saasSurface(tester);
      final repo = MockMonitoringRepository(clock: () => saasNow)..sessionRows = [_requested()];
      await tester.pumpWidget(saasTestApp(monitoring: repo, child: const Column(children: [SupportSessionStrip()])));
      await saasLoad(tester);
      await tester.tap(find.text('Review'));
      await tester.pump(const Duration(milliseconds: 400));
      await tapKey(tester, 'sess-decline');
      expect(repo.calls, ['decide:s1:false:-']);
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-chip')), findsNothing);
      expect(find.byKey(const ValueKey('sess-banner')), findsNothing);
    });

    testWidgets('a running session shows the chip and End session ends it', (tester) async {
      saasSurface(tester);
      final repo = MockMonitoringRepository(clock: () => saasNow)
        ..sessionRows = [
          SupportSessionRow(
            id: 's2',
            status: SessionStatuses.active,
            endsAt: saasNow.add(const Duration(minutes: 24, seconds: 10)),
          ),
        ];
      await tester.pumpWidget(saasTestApp(monitoring: repo, child: const Column(children: [SupportSessionStrip()])));
      await saasLoad(tester);
      expect(find.text('Support session · 24:10'), findsOneWidget);
      await tapKey(tester, 'sess-end');
      expect(repo.calls, ['end:s2']);
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-chip')), findsNothing);
    });

    testWidgets('people without support.manage see nothing', (tester) async {
      saasSurface(tester);
      final repo = MockMonitoringRepository(clock: () => saasNow)..sessionRows = [_requested()];
      await tester.pumpWidget(saasTestApp(
        session: saasSession(admin: false, support: AccessLevel.none),
        monitoring: repo,
        child: const Column(children: [SupportSessionStrip()]),
      ));
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-banner')), findsNothing);
    });

    testWidgets('VIEW holders see the chip but cannot approve', (tester) async {
      saasSurface(tester);
      final repo = MockMonitoringRepository(clock: () => saasNow)..sessionRows = [_requested()];
      await tester.pumpWidget(saasTestApp(
        session: saasSession(support: AccessLevel.view),
        monitoring: repo,
        child: const Column(children: [SupportSessionStrip()]),
      ));
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('sess-banner')), findsNothing);
    });

    test('countdown text', () {
      final end = DateTime(2026, 12, 9, 12, 30);
      expect(sessionCountdown(end, DateTime(2026, 12, 9, 12, 5, 50)), '24:10');
      expect(sessionCountdown(end, DateTime(2026, 12, 9, 13)), '00:00');
      expect(sessionMinuteChoices, [15, 30, 60]);
    });
  });
}
