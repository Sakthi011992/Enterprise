import 'dart:async';

import 'diagnostics_event.dart';
import 'diagnostics_masking.dart';

/// Where batches go. The Http one posts to `/diagnostics/client-events`.
abstract interface class DiagnosticsTransport {
  /// Sends one payload `{ deviceId?, appVersion, mode, events }`. Throws on failure.
  Future<void> send(Map<String, dynamic> payload);

  /// `GET /diagnostics/consent`, or null when it can't be read.
  Future<DiagConsent?> consent();
}

/// Queues masked client events and sends them in batches (PLAN 2.8 S-G):
/// at most [maxBatch] per call, flushed every [flushInterval] or as soon as
/// [flushThreshold] events wait, plus a heartbeat every [heartbeatInterval].
///
/// It does nothing until [start] is called, so tests and signed-out screens
/// never run its timers. Consent decides what is kept: OFF drops everything,
/// ERRORS_ONLY keeps errors, STANDARD adds warnings, FULL_DIAGNOSTIC (while
/// `fullUntil` is in the future) keeps all.
class DiagnosticsReporter {
  DiagnosticsReporter({
    required this.transport,
    required this.appVersion,
    this.mode = 'pos',
    this.deviceId,
    DateTime Function()? clock,
    this.flushInterval = const Duration(seconds: 30),
    this.heartbeatInterval = const Duration(seconds: 60),
    this.flushThreshold = 20,
    this.maxBatch = 50,
    this.maxQueue = 200,
    this.flagKeys,
  }) : _clock = clock ?? DateTime.now;

  final DiagnosticsTransport transport;
  final String appVersion;

  /// Device mode: `pos`, `kds`, `tablet`, `web` ...
  final String mode;
  final String? deviceId;
  final Duration flushInterval;
  final Duration heartbeatInterval;
  final int flushThreshold;
  final int maxBatch;
  final int maxQueue;

  /// Flags that are on for this tenant; attached to every event so the
  /// auto-rollback can watch their error rate.
  final List<String> Function()? flagKeys;

  final DateTime Function() _clock;
  final List<DiagEvent> _queue = [];
  Timer? _flushTimer;
  Timer? _heartbeatTimer;
  Future<void>? _flushing;
  String _level = DiagLevel.errorsOnly;
  DateTime? _fullUntil;
  bool _started = false;

  /// Events waiting to be sent.
  int get pending => _queue.length;
  bool get started => _started;
  String get level => _level;

  /// Starts the timers and reads the consent. Safe to call twice.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _flushTimer = Timer.periodic(flushInterval, (_) => flush());
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) => heartbeat());
    await refreshConsent();
  }

  /// Stops the timers and tries one last flush.
  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    _flushTimer?.cancel();
    _heartbeatTimer?.cancel();
    _flushTimer = null;
    _heartbeatTimer = null;
    await flush();
  }

  /// Re-reads `GET /diagnostics/consent`. A failed read keeps the level we have.
  Future<void> refreshConsent() async {
    try {
      final consent = await transport.consent();
      if (consent != null) setConsent(consent.level, consent.fullUntil);
    } catch (_) {/* keep the current level */}
  }

  /// Sets the level directly (tests, or right after the admin changes it).
  void setConsent(String level, [DateTime? fullUntil]) {
    _level = level;
    _fullUntil = fullUntil;
    if (level == DiagLevel.off) _queue.clear();
  }

  /// True when an event of [severity] is kept at the current level.
  bool allows(String severity) {
    final rank = DiagSeverity.rank(severity);
    switch (_level) {
      case DiagLevel.off:
        return false;
      case DiagLevel.errorsOnly:
        return rank >= DiagSeverity.rank(DiagSeverity.error);
      case DiagLevel.standard:
        return rank >= DiagSeverity.rank(DiagSeverity.warn);
      case DiagLevel.fullDiagnostic:
        final until = _fullUntil;
        if (until == null || !_clock().isBefore(until)) {
          return rank >= DiagSeverity.rank(DiagSeverity.warn);
        }
        return true;
      default:
        return rank >= DiagSeverity.rank(DiagSeverity.error);
    }
  }

  /// Masks and queues one event. Dropped when consent says so. Flushes at [flushThreshold].
  void report({
    required String severity,
    required String message,
    String? code,
    Map<String, dynamic> context = const {},
    int? durationMs,
  }) {
    if (!allows(severity)) return;
    _queue.add(DiagEvent(
      severity: severity,
      code: code,
      message: maskPii(message),
      at: _clock(),
      context: maskContext(context),
      flagKeys: flagKeys?.call() ?? const [],
      durationMs: durationMs,
    ));
    while (_queue.length > maxQueue) {
      _queue.removeAt(0);
    }
    if (_started && _queue.length >= flushThreshold) flush();
  }

  /// Sends everything queued, [maxBatch] events per call. A failed call keeps
  /// that batch (and the rest) for the next flush. Calls while a flush runs share it.
  Future<void> flush() => _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    while (_queue.isNotEmpty) {
      final take = _queue.length < maxBatch ? _queue.length : maxBatch;
      final batch = _queue.sublist(0, take);
      try {
        await transport.send(_payload(batch));
      } catch (_) {
        return;
      }
      _queue.removeRange(0, take < _queue.length ? take : _queue.length);
    }
  }

  /// A heartbeat is a call with no events: it updates the device's last seen time, app version and mode.
  Future<void> heartbeat() async {
    try {
      await transport.send(_payload(const []));
    } catch (_) {/* try again in a minute */}
  }

  Map<String, dynamic> _payload(List<DiagEvent> events) => {
        if (deviceId != null) 'deviceId': deviceId,
        'appVersion': appVersion,
        'mode': mode,
        'events': [for (final e in events) e.toJson()],
      };
}
