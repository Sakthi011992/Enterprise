import 'package:dio/dio.dart';

/// Error from the API, parsed from the filter shape in PLAN 1.5:
/// `{ statusCode, message, error, code?, details?, path, timestamp }`.
/// `status` is 0 when no response arrived (offline, timeout, DNS).
class ApiError implements Exception {
  const ApiError({
    required this.status,
    this.code,
    required this.message,
    this.details,
  });

  final int status;
  final String? code;
  final String message;
  final Map<String, dynamic>? details;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;

  /// Integer detail such as `attemptsLeft`, or null.
  int? intDetail(String key) {
    final v = details?[key];
    return v is num ? v.toInt() : null;
  }

  /// String detail such as `lockedUntil`, or null.
  String? stringDetail(String key) {
    final v = details?[key];
    return v is String ? v : null;
  }

  factory ApiError.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      return const ApiError(
        status: 0,
        message: "Couldn't reach the server. Check your connection.",
      );
    }
    final status = response.statusCode ?? 0;
    final data = response.data;
    if (data is Map) {
      final rawMessage = data['message'];
      // A list is the server's field-by-field validation output ("price must
      // not be less than 0", "property isActive should not exist"). That is
      // developer text, so it is turned into plain words here and never shown
      // as it is (Dec 2026).
      final message = rawMessage is List
          ? validationMessage([for (final m in rawMessage) '$m'])
          : (rawMessage is String ? rawMessage : 'Request failed ($status).');
      final rawDetails = data['details'];
      return ApiError(
        status: status,
        code: data['code'] as String?,
        message: message,
        details: rawDetails is Map ? Map<String, dynamic>.from(rawDetails) : null,
      );
    }
    return ApiError(status: status, message: 'Request failed ($status).');
  }

  /// Converts anything thrown by Dio into an [ApiError]; other errors pass as
  /// a status-0 error.
  factory ApiError.from(Object error) {
    if (error is ApiError) return error;
    if (error is DioException) return ApiError.fromDio(error);
    return ApiError(status: 0, message: error.toString());
  }

  @override
  String toString() => 'ApiError($status, ${code ?? '-'}): $message';
}

/// Plain words for the server's validation list. Fields the app sent but the
/// server does not take ("should not exist") mean the app and server are out of
/// step, which the user cannot fix by editing the form.
String validationMessage(List<String> raw) {
  if (raw.isEmpty) return "That wasn't accepted. Check the details and try again.";
  if (raw.any((m) => m.endsWith('should not exist'))) {
    return "This change couldn't be saved. Refresh and try again, or update the app if it keeps happening.";
  }
  final fields = <String>[];
  for (final m in raw) {
    final first = m.split(' ').first.split('.').last;
    final words = first
        .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (x) => '${x[1]} ${x[2]}')
        .toLowerCase();
    if (words.isNotEmpty && RegExp(r'^[a-z][a-z0-9 ]*$').hasMatch(words) && !fields.contains(words)) {
      fields.add(words);
    }
  }
  if (fields.isEmpty) return "That wasn't accepted. Check the details and try again.";
  final list = fields.length == 1
      ? fields.first
      : '${fields.sublist(0, fields.length - 1).join(', ')} and ${fields.last}';
  return 'Check the $list, then try again.';
}

/// Plain words for an error shown on screen, never raw developer text such as
/// "DioException [bad response] 403" (QA B-4, Dec 2026).
String friendlyError(Object error) {
  final e = ApiError.from(error);
  if (e.status == 403) return "You don't have access to this. Ask an owner or admin if you need it.";
  if (e.status == 401) return 'Your session has ended. Sign in again.';
  if (e.isNetwork && error is! ApiError && error is! DioException) {
    // Not from the server at all (a bug or a bad reply): keep the detail out of sight.
    return 'Something went wrong. Try again.';
  }
  if (e.status >= 500) return 'The server had a problem. Try again in a moment.';
  return e.message;
}
