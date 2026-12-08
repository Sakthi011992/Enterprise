/// Severities of `POST /diagnostics/client-events` (PLAN 2.6).
abstract final class DiagSeverity {
  static const debug = 'DEBUG';
  static const info = 'INFO';
  static const warn = 'WARN';
  static const error = 'ERROR';

  static int rank(String severity) => switch (severity) {
        debug => 0,
        info => 1,
        warn => 2,
        _ => 3,
      };
}

/// Consent levels of `GET /diagnostics/consent`.
abstract final class DiagLevel {
  static const off = 'OFF';
  static const errorsOnly = 'ERRORS_ONLY';
  static const standard = 'STANDARD';
  static const fullDiagnostic = 'FULL_DIAGNOSTIC';
}

/// One client event, already masked: `{ severity, code, message, context, at, flagKeys }`.
class DiagEvent {
  const DiagEvent({
    required this.severity,
    required this.message,
    required this.at,
    this.code,
    this.context = const {},
    this.flagKeys = const [],
    this.durationMs,
  });

  final String severity;
  final String message;
  final DateTime at;
  final String? code;
  final Map<String, dynamic> context;
  final List<String> flagKeys;
  final int? durationMs;

  Map<String, dynamic> toJson() => {
        'severity': severity,
        if (code != null) 'code': code,
        'message': message,
        'context': {
          ...context,
          if (durationMs != null) 'durationMs': durationMs,
        },
        'at': at.toUtc().toIso8601String(),
        'flagKeys': flagKeys,
      };
}

/// What the reporter needs from `GET /diagnostics/consent`.
class DiagConsent {
  const DiagConsent({required this.level, this.fullUntil});

  final String level;
  final DateTime? fullUntil;

  factory DiagConsent.fromJson(Map<String, dynamic> json) => DiagConsent(
        level: (json['level'] as String?) ?? DiagLevel.errorsOnly,
        fullUntil: DateTime.tryParse((json['fullUntil'] as String?) ?? ''),
      );
}
