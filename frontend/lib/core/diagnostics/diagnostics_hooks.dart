import 'dart:ui' show ErrorCallback, FrameTiming, PlatformDispatcher, TimingsCallback;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'diagnostics_event.dart';
import 'diagnostics_reporter.dart';

/// A frame slower than this is reported as a WARN `SLOW_FRAME`.
const slowFrameThreshold = Duration(milliseconds: 700);

/// Reports a frame when its total time is over [slowFrameThreshold].
void reportSlowFrames(DiagnosticsReporter reporter, List<FrameTiming> timings) {
  for (final timing in timings) {
    final span = timing.totalSpan;
    if (span > slowFrameThreshold) {
      reporter.report(
        severity: DiagSeverity.warn,
        code: 'SLOW_FRAME',
        message: 'Frame took ${span.inMilliseconds} ms',
        durationMs: span.inMilliseconds,
      );
    }
  }
}

/// Global error hooks: `FlutterError.onError`, `PlatformDispatcher.onError` and
/// the slow-frame timings callback. Chains to whatever was installed before and
/// puts it back on [uninstall]. Nothing installs it in tests unless a test calls [install].
class DiagnosticsHooks {
  DiagnosticsHooks(this.reporter);

  final DiagnosticsReporter reporter;

  FlutterExceptionHandler? _previousFlutter;
  ErrorCallback? _previousPlatform;
  TimingsCallback? _timings;
  bool _installed = false;

  bool get installed => _installed;

  void install() {
    if (_installed) return;
    _installed = true;
    _previousFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      reporter.report(
        severity: DiagSeverity.error,
        code: 'FLUTTER_ERROR',
        message: details.exceptionAsString(),
        context: {'library': details.library ?? ''},
      );
      final previous = _previousFlutter;
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    _previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      reporter.report(
        severity: DiagSeverity.error,
        code: 'UNCAUGHT_ERROR',
        message: error.toString(),
        context: {'stack': stack.toString().split('\n').take(6).join('\n')},
      );
      final previous = _previousPlatform;
      return previous != null ? previous(error, stack) : false;
    };
    _timings = (timings) => reportSlowFrames(reporter, timings);
    SchedulerBinding.instance.addTimingsCallback(_timings!);
  }

  void uninstall() {
    if (!_installed) return;
    _installed = false;
    FlutterError.onError = _previousFlutter;
    PlatformDispatcher.instance.onError = _previousPlatform;
    final timings = _timings;
    if (timings != null) SchedulerBinding.instance.removeTimingsCallback(timings);
    _timings = null;
  }
}
