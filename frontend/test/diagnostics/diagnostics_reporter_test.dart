import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/diagnostics/diagnostics_event.dart';
import 'package:pos_billing/core/diagnostics/diagnostics_interceptor.dart';
import 'package:pos_billing/core/diagnostics/diagnostics_masking.dart';
import 'package:pos_billing/core/diagnostics/diagnostics_providers.dart';
import 'package:pos_billing/core/diagnostics/diagnostics_reporter.dart';
import 'package:pos_billing/core/diagnostics/support_commands.dart';
import 'package:pos_billing/core/providers.dart';

import '../entitlements/saas_test_helpers.dart';
import '../guest_requests/guest_test_helpers.dart';

class _FakeTransport implements DiagnosticsTransport {
  final List<Map<String, dynamic>> sent = [];
  DiagConsent? consentValue = const DiagConsent(level: DiagLevel.errorsOnly);
  bool failing = false;

  @override
  Future<DiagConsent?> consent() async => consentValue;

  @override
  Future<void> send(Map<String, dynamic> payload) async {
    if (failing) throw Exception('offline');
    sent.add(payload);
  }

  List<int> get batchSizes => [
        for (final p in sent) (p['events'] as List).length,
      ];
}

DiagnosticsReporter _reporter(
  _FakeTransport transport, {
  int flushThreshold = 1000,
  String level = DiagLevel.errorsOnly,
}) {
  final r = DiagnosticsReporter(
    transport: transport,
    appVersion: '3.8.2',
    mode: 'pos',
    deviceId: 'dev-1',
    clock: () => saasNow,
    flushThreshold: flushThreshold,
    flagKeys: () => const ['qr_ordering.v2'],
  );
  r.setConsent(level);
  return r;
}

ErrorInterceptorHandler _handler() {
  final h = ErrorInterceptorHandler();
  h.future.ignore();
  return h;
}

void _error(DiagnosticsReporter r, [String message = 'boom']) =>
    r.report(severity: DiagSeverity.error, code: 'X', message: message);

void main() {
  group('masking', () {
    test('phones keep the last four digits', () {
      expect(maskPii('Call 9876543210 now'), 'Call ••••3210 now');
      expect(maskPii('Call +91 98765 43210'), 'Call ••••3210');
      expect(maskPii('phone 98765-43210'), 'phone ••••3210');
    });

    test('emails, cards, secrets and amounts', () {
      expect(maskPii('mail asha@example.com'), 'mail [email]');
      expect(maskPii('card 4111 1111 1111 1111 declined'), 'card [card] declined');
      expect(maskPii('login pin=1234 failed'), 'login pin=••• failed');
      expect(maskPii('paid ₹1,250.50'), 'paid ₹•••');
    });

    test('ids, dates and short numbers are left alone', () {
      expect(maskPii('ORD-20261208-0042 at 2026-12-08'), 'ORD-20261208-0042 at 2026-12-08');
      expect(maskPii('order 123456 table 7'), 'order 123456 table 7');
      expect(maskPii('id 3fa85f64-5717-4562-b3fc-2c963f66afa6'), 'id 3fa85f64-5717-4562-b3fc-2c963f66afa6');
    });

    test('context: sensitive keys are masked whole, the rest goes through the text mask', () {
      final out = maskContext({
        'customerName': 'Asha Rao',
        'phone': '9876543210',
        'path': '/orders',
        'note': 'ring 9876543210',
        'nested': {'email': 'a@b.co', 'count': 3},
      });
      expect(out['customerName'], '•••');
      expect(out['phone'], '••••3210');
      expect(out['path'], '/orders');
      expect(out['note'], 'ring ••••3210');
      expect((out['nested'] as Map)['email'], '•••');
      expect((out['nested'] as Map)['count'], 3);
    });
  });

  group('reporter', () {
    test('masks the message and the context before queueing', () async {
      final t = _FakeTransport();
      final r = _reporter(t);
      r.report(
        severity: DiagSeverity.error,
        code: 'HTTP_500',
        message: 'Failed for 9876543210 / asha@example.com',
        context: {'phone': '9876543210'},
      );
      await r.flush();
      final e = (t.sent.single['events'] as List).single as Map;
      expect(e['message'], 'Failed for ••••3210 / [email]');
      expect((e['context'] as Map)['phone'], '••••3210');
      expect(e['flagKeys'], ['qr_ordering.v2']);
      expect(e['severity'], 'ERROR');
      expect(t.sent.single['appVersion'], '3.8.2');
      expect(t.sent.single['deviceId'], 'dev-1');
    });

    test('sends at most 50 events per call', () async {
      final t = _FakeTransport();
      final r = _reporter(t);
      for (var i = 0; i < 120; i++) {
        _error(r, 'e$i');
      }
      expect(r.pending, 120);
      await r.flush();
      expect(t.batchSizes, [50, 50, 20]);
      expect(r.pending, 0);
    });

    test('flushes by itself at 20 events once started, and stop cancels the timers', () async {
      final t = _FakeTransport();
      final r = _reporter(t, flushThreshold: 20);
      await r.start();
      for (var i = 0; i < 19; i++) {
        _error(r, 'e$i');
      }
      await Future<void>.delayed(Duration.zero);
      expect(t.sent, isEmpty);
      _error(r, 'e19');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(t.batchSizes, [20]);
      await r.stop();
      expect(r.started, isFalse);
    });

    test('does nothing before start: no timers, no automatic flush', () async {
      final t = _FakeTransport();
      final r = _reporter(t, flushThreshold: 2);
      _error(r);
      _error(r);
      await Future<void>.delayed(Duration.zero);
      expect(t.sent, isEmpty);
      expect(r.pending, 2);
    });

    test('a failed send keeps the events for the next flush', () async {
      final t = _FakeTransport()..failing = true;
      final r = _reporter(t);
      _error(r);
      await r.flush();
      expect(r.pending, 1);
      t.failing = false;
      await r.flush();
      expect(t.batchSizes, [1]);
      expect(r.pending, 0);
    });

    test('heartbeat is a call with no events', () async {
      final t = _FakeTransport();
      final r = _reporter(t);
      await r.heartbeat();
      expect(t.batchSizes, [0]);
      expect(t.sent.single['mode'], 'pos');
    });

    test('consent OFF drops everything, and a switch to OFF clears the queue', () async {
      final t = _FakeTransport();
      final r = _reporter(t, level: DiagLevel.off);
      _error(r);
      expect(r.pending, 0);
      r.setConsent(DiagLevel.errorsOnly);
      _error(r);
      expect(r.pending, 1);
      r.setConsent(DiagLevel.off);
      expect(r.pending, 0);
    });

    test('levels filter by severity', () {
      final t = _FakeTransport();
      final r = _reporter(t);
      expect(r.allows(DiagSeverity.error), isTrue);
      expect(r.allows(DiagSeverity.warn), isFalse);
      r.setConsent(DiagLevel.standard);
      expect(r.allows(DiagSeverity.warn), isTrue);
      expect(r.allows(DiagSeverity.info), isFalse);
      r.setConsent(DiagLevel.fullDiagnostic, saasNow.add(const Duration(hours: 1)));
      expect(r.allows(DiagSeverity.debug), isTrue);
      r.setConsent(DiagLevel.fullDiagnostic, saasNow.subtract(const Duration(minutes: 1)));
      expect(r.allows(DiagSeverity.debug), isFalse);
      expect(r.allows(DiagSeverity.warn), isTrue);
    });

    test('the queue is capped', () {
      final t = _FakeTransport();
      final r = DiagnosticsReporter(transport: t, appVersion: '1', maxQueue: 5, flushThreshold: 1000, clock: () => saasNow);
      r.setConsent(DiagLevel.errorsOnly);
      for (var i = 0; i < 9; i++) {
        _error(r, 'e$i');
      }
      expect(r.pending, 5);
    });

    test('start reads the consent', () async {
      final t = _FakeTransport()..consentValue = const DiagConsent(level: DiagLevel.off);
      final r = _reporter(t);
      await r.start();
      expect(r.level, DiagLevel.off);
      await r.stop();
    });
  });

  group('dio interceptor', () {
    DioException fail({int? status, DioExceptionType type = DioExceptionType.badResponse, String path = '/orders'}) {
      final req = RequestOptions(path: path, method: 'POST');
      return DioException(
        requestOptions: req,
        type: type,
        response: status == null ? null : Response(requestOptions: req, statusCode: status),
      );
    }

    test('5xx and timeouts are reported, other errors are not', () async {
      final t = _FakeTransport();
      final r = _reporter(t);
      final i = DiagnosticsInterceptor(r);
      i.onError(fail(status: 503), _handler());
      i.onError(fail(type: DioExceptionType.receiveTimeout), _handler());
      i.onError(fail(status: 404), _handler());
      i.onError(fail(type: DioExceptionType.connectionError), _handler());
      i.onError(fail(status: 500, path: '/diagnostics/client-events'), _handler());
      expect(r.pending, 2);
      await r.flush();
      final events = (t.sent.single['events'] as List).cast<Map>();
      expect(events.map((e) => e['code']), ['HTTP_503', 'HTTP_TIMEOUT']);
    });
  });

  group('support commands', () {
    Future<bool> run(Map<String, dynamic> payload, List<Override> overrides) {
      final c = ProviderContainer(overrides: [
        sessionStoreProvider.overrideWithValue(FakeSessionStore(saasSession())),
        ...overrides,
      ]);
      addTearDown(c.dispose);
      final p = Provider<Future<bool>>((ref) => handleSupportCommand(ref, payload));
      return c.read(p);
    }

    test('RESTART_APP restarts, other devices are ignored, unknown actions are refused', () async {
      var restarts = 0;
      final restart = restartAppProvider.overrideWithValue(() async {
        restarts++;
      });
      expect(await run({'action': 'RESTART_APP'}, [restart]), isTrue);
      expect(restarts, 1);
      expect(
        await run({'action': 'RESTART_APP', 'deviceId': 'd2'}, [restart, ownDeviceIdProvider.overrideWithValue('d1')]),
        isFalse,
      );
      expect(restarts, 1);
      expect(
        await run({'action': 'RESTART_APP', 'deviceId': 'd1'}, [restart, ownDeviceIdProvider.overrideWithValue('d1')]),
        isTrue,
      );
      expect(await run({'action': 'DANCE'}, [restart]), isFalse);
      expect(await run({}, [restart]), isFalse);
    });

    test('CLEAR_PRINT_QUEUE reports unsupported when the app has no print queue', () async {
      final t = _FakeTransport();
      final r = _reporter(t, level: DiagLevel.standard);
      final handled = await run({'action': 'CLEAR_PRINT_QUEUE'}, [diagnosticsReporterProvider.overrideWithValue(r)]);
      expect(handled, isFalse);
      await r.flush();
      final events = (t.sent.single['events'] as List).cast<Map>();
      expect(events.single['code'], 'COMMAND_UNSUPPORTED');
    });

    test('CLEAR_PRINT_QUEUE runs a supplied print-queue clearer', () async {
      var cleared = 0;
      final handled = await run({'action': 'CLEAR_PRINT_QUEUE'}, [
        clearPrintQueueProvider.overrideWithValue(() async {
          cleared++;
          return true;
        }),
      ]);
      expect(handled, isTrue);
      expect(cleared, 1);
    });

    test('VERBOSE_LOGS re-reads the consent', () async {
      final t = _FakeTransport()..consentValue = const DiagConsent(level: DiagLevel.fullDiagnostic);
      final r = _reporter(t);
      expect(await run({'action': 'VERBOSE_LOGS'}, [diagnosticsReporterProvider.overrideWithValue(r)]), isTrue);
      expect(r.level, DiagLevel.fullDiagnostic);
    });
  });
}
