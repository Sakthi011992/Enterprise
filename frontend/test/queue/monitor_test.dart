import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/queue/data/monitor_repository.dart';
import 'package:pos_billing/features/queue/presentation/monitor/monitor_controller.dart';
import 'package:pos_billing/features/queue/presentation/monitor/monitor_screen.dart';

import 'queue_test_utils.dart';

/// Returns [view] while [error] is null, otherwise throws [error].
class _FakeMonitorRepo implements MonitorRepository {
  _FakeMonitorRepo(this.view, {this.error});

  MonitorView view;
  Object? error;
  int calls = 0;

  @override
  Future<MonitorView> fetch() async {
    calls++;
    final e = error;
    if (e != null) throw e;
    return view;
  }
}

List<Override> _overrides(MonitorRepository repo, {Duration? rotate}) => [
      monitorRepositoryProvider.overrideWithValue(repo),
      monitorPollIntervalProvider.overrideWithValue(null),
      monitorRotateIntervalProvider.overrideWithValue(rotate),
      monitorClockIntervalProvider.overrideWithValue(null),
      monitorPulseProvider.overrideWithValue(false),
    ];

const _tv = Size(1920, 1080);

FontWeight? _weightOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.fontWeight;

void main() {
  testWidgets('renders now calling, waiting and up next from the board fixture', (tester) async {
    await pumpQueue(tester, const QueueMonitorScreen(),
        overrides: _overrides(MockMonitorRepository()), size: _tv);

    // Header and footer.
    expect(find.text('Pegs & Bottles · Waiting list'), findsOneWidget);
    expect(find.byKey(const Key('queue-monitor-clock')), findsOneWidget);
    expect(find.text('Names are shortened for privacy. Updates are also sent on WhatsApp.'), findsOneWidget);

    // Now calling.
    expect(find.text('NOW CALLING'), findsOneWidget);
    expect(find.text('W-008'), findsOneWidget);
    expect(find.text('Rahul S.'), findsOneWidget);
    expect(find.text('Your table is ready. Please come to the host desk.'), findsOneWidget);

    // Waiting.
    expect(find.text('WAITING'), findsOneWidget);
    expect(find.text('W-011'), findsOneWidget);
    expect(find.text('Vikram · 3'), findsOneWidget);
    expect(find.text('On hold'), findsOneWidget);
    expect(find.text('W-012'), findsOneWidget);
    expect(find.text('Ananya · 2'), findsOneWidget);
    expect(find.text('~20 min'), findsOneWidget);
    expect(find.text('Group · 8'), findsOneWidget);
    expect(find.text('~35 min'), findsOneWidget);
    expect(find.text('Deepa · 2'), findsOneWidget);
    expect(find.text('~25 min'), findsOneWidget);

    // Up next and promo.
    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('W-009'), findsOneWidget);
    expect(find.text('Sana K. · 6'), findsOneWidget);
    expect(find.text('W-010'), findsOneWidget);
    expect(find.text('Priya M. · 2'), findsOneWidget);
    expect(find.text('Happy hour at the bar until 8 pm'), findsOneWidget);
    expect(find.byKey(const Key('queue-monitor-qr')), findsOneWidget);
    expect(find.byKey(const Key('queue-monitor-reconnecting')), findsNothing);
  });

  testWidgets('QR code is hidden when self-join is off', (tester) async {
    await pumpQueue(tester, const QueueMonitorScreen(),
        overrides: _overrides(MockMonitorRepository(selfJoinUrl: null)), size: _tv);
    expect(find.text('W-008'), findsOneWidget);
    expect(find.byKey(const Key('queue-monitor-qr')), findsNothing);
    expect(find.text('Scan to join the queue from your phone'), findsNothing);
  });

  testWidgets('empty queue shows the idle copy', (tester) async {
    final repo = _FakeMonitorRepo(MonitorView(outletName: 'Pegs & Bottles', now: DateTime(2026, 11, 30, 21, 44)));
    await pumpQueue(tester, const QueueMonitorScreen(), overrides: _overrides(repo), size: _tv);
    expect(find.text('No one is being called right now'), findsOneWidget);
    expect(find.text('No one is waiting'), findsOneWidget);
  });

  testWidgets('keeps the last data and shows "Reconnecting" when a poll fails', (tester) async {
    final repo = _FakeMonitorRepo((await MockMonitorRepository().fetch()));
    await pumpQueue(tester, const QueueMonitorScreen(), overrides: _overrides(repo), size: _tv);
    expect(find.text('W-008'), findsOneWidget);

    repo.error = const ApiError(status: 0, message: 'offline');
    final container = ProviderScope.containerOf(tester.element(find.byType(QueueMonitorScreen)));
    await container.read(monitorControllerProvider.notifier).refresh();
    await tester.pump();

    expect(repo.calls, 2);
    expect(find.byKey(const Key('queue-monitor-reconnecting')), findsOneWidget);
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(find.text('W-008'), findsOneWidget);
    expect(find.text('Vikram · 3'), findsOneWidget);

    // It recovers on the next good poll.
    repo.error = null;
    await container.read(monitorControllerProvider.notifier).refresh();
    await tester.pump();
    expect(find.byKey(const Key('queue-monitor-reconnecting')), findsNothing);
  });

  testWidgets('before the first load a failure shows the connecting state', (tester) async {
    final repo = _FakeMonitorRepo(MonitorView(outletName: '', now: DateTime.now()),
        error: const ApiError(status: 0, message: 'offline'));
    await pumpQueue(tester, const QueueMonitorScreen(), overrides: _overrides(repo), size: _tv);
    expect(find.text('Connecting to the waiting list…'), findsOneWidget);
    expect(find.text('Reconnecting…'), findsOneWidget);
  });

  testWidgets('a refused device key shows the unpaired state', (tester) async {
    final repo = _FakeMonitorRepo(MonitorView(outletName: '', now: DateTime.now()),
        error: const ApiError(status: 401, code: 'DEVICE_INVALID', message: 'bad key'));
    await pumpQueue(tester, const QueueMonitorScreen(), overrides: _overrides(repo), size: _tv);
    expect(find.text('This screen is not paired. Enter the TV device key, then reload.'), findsOneWidget);
    expect(find.text('Enter device key'), findsOneWidget);
  });

  testWidgets('rotates through the view languages', (tester) async {
    await pumpQueue(tester, const QueueMonitorScreen(),
        overrides: _overrides(MockMonitorRepository(), rotate: const Duration(seconds: 15)), size: _tv);
    expect(_weightOf(tester, 'English'), FontWeight.w700);
    expect(_weightOf(tester, 'தமிழ்'), FontWeight.w400);

    await tester.pump(const Duration(seconds: 15));
    expect(_weightOf(tester, 'தமிழ்'), FontWeight.w700);
    expect(_weightOf(tester, 'English'), FontWeight.w400);

    await tester.pump(const Duration(seconds: 15));
    expect(_weightOf(tester, 'हिन्दी'), FontWeight.w700);

    await tester.pump(const Duration(seconds: 15));
    expect(_weightOf(tester, 'English'), FontWeight.w700);

    // Dispose the screen so its timers stop.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('monitorLocale maps codes and falls back to English', () {
    expect(monitorLocale('ta'), const Locale('ta'));
    expect(monitorLocale('hi-IN'), const Locale('hi'));
    expect(monitorLocale('xx'), const Locale('en'));
  });

  test('MonitorView.fromJson reads the PLAN 2.7 shape', () {
    final view = MonitorView.fromJson({
      'outletName': 'Pegs & Bottles',
      'now': '2026-11-30T21:44:00.000Z',
      'languages': ['en', 'ta'],
      'nowCalling': [
        {'token': 'W-008', 'name': 'Rahul S.'}
      ],
      'waiting': [
        {'token': 'W-011', 'name': 'Vikram', 'partySize': 3, 'status': 'ON_HOLD', 'etaMinutes': null},
        {'token': 'W-012', 'name': 'Ananya', 'partySize': 2, 'status': 'WAITING', 'etaMinutes': 20},
      ],
      'upNext': [
        {'token': 'W-009', 'name': 'Sana K.', 'partySize': 6}
      ],
      'promo': ['a', 'b'],
      'selfJoinUrl': null,
    });
    expect(view.languages, ['en', 'ta']);
    expect(view.nowCalling.single.token, 'W-008');
    expect(view.waiting.first.onHold, isTrue);
    expect(view.waiting.last.etaMinutes, 20);
    expect(view.upNext.single.partySize, 6);
    expect(view.selfJoinUrl, isNull);
  });
}
