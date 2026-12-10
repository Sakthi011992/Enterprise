import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import '../entitlements/entitlements_provider.dart';
import '../providers.dart';
import 'diagnostics_hooks.dart';
import 'diagnostics_interceptor.dart';
import 'diagnostics_reporter.dart';
import 'diagnostics_transport.dart';

/// App version sent with every report: `--dart-define=APP_VERSION=3.8.2`.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// Id of this device when the app knows it (paired tablets), else null.
final ownDeviceIdProvider = Provider<String?>((ref) => null);

/// The reporter. Created on first read and NOT started: only
/// [saasLifecycleProvider] starts it, so tests never run its timers.
final diagnosticsReporterProvider = Provider<DiagnosticsReporter>((ref) {
  final reporter = DiagnosticsReporter(
    transport: HttpDiagnosticsTransport(ref.watch(dioProvider)),
    appVersion: appVersion,
    deviceId: ref.watch(ownDeviceIdProvider),
    flagKeys: () {
      final flags = ref.read(entitlementsProvider).flags;
      return [
        for (final e in flags.entries)
          if (e.value) e.key,
      ];
    },
  );
  ref.onDispose(() {
    reporter.stop();
  });
  return reporter;
});

/// Starts the reporter, the global error hooks and the Dio interceptor while a
/// person is signed in, and stops them on sign-out. Watched by the app, not by tests.
final diagnosticsLifecycleProvider = Provider<void>((ref) {
  final signedIn = ref.watch(sessionProvider.select((s) => s.session != null));
  if (!signedIn) return;
  final reporter = ref.read(diagnosticsReporterProvider);
  final dio = ref.read(dioProvider);
  final hooks = DiagnosticsHooks(reporter)..install();
  final Interceptor interceptor = DiagnosticsInterceptor(reporter);
  dio.interceptors.add(interceptor);
  reporter.start();
  ref.onDispose(() {
    dio.interceptors.remove(interceptor);
    hooks.uninstall();
    reporter.stop();
  });
});
