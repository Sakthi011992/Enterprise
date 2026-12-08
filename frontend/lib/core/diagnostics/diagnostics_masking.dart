/// Client-side masking, applied before an event is queued (the server masks again).
library;

const maskDots = '•••';

final _email = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}');

/// A run of digits that may be split by single spaces or dashes, not glued to
/// letters, dashes or other digits (so UUIDs and ids like ORD-20261208-0042 stay).
final _digitRun = RegExp(r'(?<![A-Za-z0-9\-])\+?\d(?:[ \-]?\d){7,18}(?![A-Za-z0-9\-])');

final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}');

final _secretPair = RegExp(r'\b(pin|password|passcode|otp|token|secret)\s*[=:]\s*[^\s,;&]+', caseSensitive: false);

final _rupees = RegExp(r'₹\s?[\d,]+(?:\.\d+)?');

/// Keys whose value is masked whole when it is a string.
final sensitiveKey = RegExp(r'name|phone|email|card|pin|password|token|otp|address', caseSensitive: false);

/// `••••7720`: the last four digits of [raw], the rest dots.
String maskDigits(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  final tail = digits.length >= 4 ? digits.substring(digits.length - 4) : digits;
  return '••••$tail';
}

/// Masks phones (keeps the last four digits), card-like numbers, emails,
/// `pin=` / `password=` pairs and rupee amounts in free text.
String maskPii(String text) {
  var out = text.replaceAll(_email, '[email]');
  out = out.replaceAllMapped(_digitRun, (m) {
    final raw = m.group(0)!;
    if (_isoDate.hasMatch(raw)) return raw;
    final digits = raw.replaceAll(RegExp(r'\D'), '').length;
    if (digits >= 13 && digits <= 19) return '[card]';
    final plus = raw.startsWith('+');
    if ((digits >= 10 && digits <= 12) || (plus && digits >= 8 && digits <= 15)) return maskDigits(raw);
    return raw;
  });
  out = out.replaceAllMapped(_secretPair, (m) => '${m.group(1)}=$maskDots');
  out = out.replaceAll(_rupees, '₹$maskDots');
  return out;
}

/// Deep copy of [value] with sensitive keys masked and every other string run through [maskPii].
Object? maskValue(Object? value, {String? key}) {
  if (value is String) {
    if (key != null && sensitiveKey.hasMatch(key)) {
      return RegExp(r'phone', caseSensitive: false).hasMatch(key) ? maskDigits(value) : maskDots;
    }
    return maskPii(value);
  }
  if (value is Map) {
    return {for (final e in value.entries) e.key.toString(): maskValue(e.value, key: e.key.toString())};
  }
  if (value is List) return [for (final e in value) maskValue(e, key: key)];
  return value;
}

/// [maskValue] for a context map.
Map<String, dynamic> maskContext(Map<String, dynamic> context) =>
    Map<String, dynamic>.from(maskValue(context) as Map);
