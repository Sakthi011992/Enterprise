/// Pure CRM rules: form validation, birthday text, points maths. No Flutter
/// imports, so the tests stay fast.
library;

import '../../pos/presentation/pos_format.dart' show groupIndian;
import '../../queue/domain/queue_rules.dart' show normalisePhone;

/// Placeholder year for a birthday typed without one (PLAN 2.1).
const unknownBirthYear = 2000;

const maxNotesLength = 500;
const minReasonLength = 3;
const maxReasonLength = 120;
const maxAdjustPoints = 100000;

/// `98765 43210` style input to E.164, or null when it is not a phone number.
String? crmNormalisePhone(String input) => normalisePhone(input);

/// "1,24,000" style grouping for points and counts.
String formatCount(int value) {
  final negative = value < 0;
  final body = groupIndian(value.abs().toString());
  return negative ? '-$body' : body;
}

/// `DD-MM` or `DD-MM-YYYY` (also `/` or space separated) to `YYYY-MM-DD`.
/// Empty input gives null. Returns `''` when the text is not a real date.
String? birthdayToWire(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final m = RegExp(r'^(\d{1,2})[-/ ](\d{1,2})(?:[-/ ](\d{4}))?$').firstMatch(text);
  if (m == null) return '';
  final day = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final year = m.group(3) == null ? unknownBirthYear : int.parse(m.group(3)!);
  if (month < 1 || month > 12 || day < 1) return '';
  final real = DateTime(year, month, day);
  if (real.month != month || real.day != day) return '';
  return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// `YYYY-MM-DD` to the text of the edit field: `22-11`, or `22-11-1990` when
/// the year is real.
String birthdayFieldText(String? wire) {
  final parts = _parts(wire);
  if (parts == null) return '';
  final base = '${parts.$3.toString().padLeft(2, '0')}-${parts.$2.toString().padLeft(2, '0')}';
  return parts.$1 == unknownBirthYear ? base : '$base-${parts.$1}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "22 Nov" (the board form), or an empty string when there is no birthday.
String birthdayDisplay(String? wire) {
  final parts = _parts(wire);
  if (parts == null) return '';
  return '${parts.$3} ${_months[parts.$2 - 1]}';
}

(int, int, int)? _parts(String? wire) {
  if (wire == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(wire);
  if (m == null) return null;
  final month = int.parse(m.group(2)!);
  if (month < 1 || month > 12) return null;
  return (int.parse(m.group(1)!), month, int.parse(m.group(3)!));
}

/// Which fields of the customer form are wrong. A null field is fine.
class CustomerFormErrors {
  const CustomerFormErrors({this.name, this.phone, this.email, this.birthday, this.notes});

  final CustomerFieldError? name;
  final CustomerFieldError? phone;
  final CustomerFieldError? email;
  final CustomerFieldError? birthday;
  final CustomerFieldError? notes;

  bool get hasErrors =>
      name != null || phone != null || email != null || birthday != null || notes != null;
}

enum CustomerFieldError { required, invalid, tooLong }

/// Checks the form. [editing] means an existing profile, where the phone may
/// be left empty (it is never returned, so an empty field keeps it).
CustomerFormErrors validateCustomerForm({
  required String name,
  required String phone,
  required String email,
  required String birthday,
  required String notes,
  bool editing = false,
}) {
  final phoneText = phone.trim();
  final emailText = email.trim();
  return CustomerFormErrors(
    name: name.trim().isEmpty ? CustomerFieldError.required : null,
    phone: phoneText.isEmpty ? null : (crmNormalisePhone(phoneText) == null ? CustomerFieldError.invalid : null),
    email: emailText.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(emailText)
        ? null
        : CustomerFieldError.invalid,
    birthday: birthdayToWire(birthday) == '' ? CustomerFieldError.invalid : null,
    notes: notes.length > maxNotesLength ? CustomerFieldError.tooLong : null,
  );
}

/// Why an adjust-points request is not valid yet. Null means it can be sent.
enum AdjustError { zero, tooLarge, reasonShort, reasonLong, negativeBalance, notANumber }

AdjustError? validateAdjust({required String points, required String reason, required int balance}) {
  final value = int.tryParse(points.trim().replaceFirst('+', ''));
  if (value == null) return points.trim().isEmpty ? AdjustError.zero : AdjustError.notANumber;
  if (value == 0) return AdjustError.zero;
  if (value.abs() > maxAdjustPoints) return AdjustError.tooLarge;
  final r = reason.trim();
  if (r.length < minReasonLength) return AdjustError.reasonShort;
  if (r.length > maxReasonLength) return AdjustError.reasonLong;
  if (balance + value < 0) return AdjustError.negativeBalance;
  return null;
}

/// The word the erase dialog asks for.
const eraseWord = 'ERASE';

bool eraseConfirmed(String typed) => typed.trim() == eraseWord;

/// Rounds half up to paise.
double _paise(num v) => (v * 100).round() / 100;

/// Rupees for [points] at [pointValue] each, two decimals.
double pointsValue(int points, num pointValue) => _paise(points * pointValue);

/// The most points staff may redeem against a share that is [due] rupees.
/// [redeemable] is the server's `redeemable.points` for the whole bill; the
/// share's own due caps it too.
int redeemCap({required int redeemable, required num pointValue, required num due}) {
  if (redeemable <= 0 || pointValue <= 0 || due <= 0) return 0;
  final byDue = (due / pointValue + 1e-9).floor();
  return redeemable < byDue ? redeemable : byDue;
}

/// Parses the points field. Anything that is not a whole number above zero
/// gives 0; the result is capped at [cap].
int parseRedeemPoints(String text, {required int cap}) {
  final value = int.tryParse(text.trim()) ?? 0;
  if (value <= 0) return 0;
  return value > cap ? cap : value;
}

/// "2 Nov" in local time.
String shortDate(DateTime when) {
  final d = when.toLocal();
  return '${d.day} ${_months[d.month - 1]}';
}

/// "2 Nov, 8:30 pm" in local time.
String shortDateTime(DateTime when) {
  final d = when.toLocal();
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${shortDate(d)}, $hour12:$minute ${d.hour < 12 ? 'am' : 'pm'}';
}

/// True when [when] falls on the same calendar day as [now].
bool isSameDay(DateTime when, DateTime now) {
  final a = when.toLocal();
  final b = now.toLocal();
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Why a tier list is not valid (mirrors `CRM_CONFIG_INVALID`).
enum TierError { empty, nameMissing, firstNotZero, notAscending, duplicateKey, multiplierRange }

/// Checks the tiers the way the server does: the first starts at 0, spends
/// strictly rise, keys are unique, multipliers sit between 1 and 10.
TierError? validateTiers(List<CrmLoyaltyTierDraft> tiers) {
  if (tiers.isEmpty) return TierError.empty;
  final keys = <String>{};
  num? previous;
  for (var i = 0; i < tiers.length; i++) {
    final t = tiers[i];
    if (t.name.trim().isEmpty) return TierError.nameMissing;
    if (!keys.add(t.key)) return TierError.duplicateKey;
    if (t.multiplier < 1 || t.multiplier > 10) return TierError.multiplierRange;
    if (i == 0 && t.minLifetimeSpend != 0) return TierError.firstNotZero;
    if (previous != null && t.minLifetimeSpend <= previous) return TierError.notAscending;
    previous = t.minLifetimeSpend;
  }
  return null;
}

/// A tier as typed on the tiers tab (numbers already parsed).
class CrmLoyaltyTierDraft {
  const CrmLoyaltyTierDraft({
    required this.key,
    required this.name,
    required this.minLifetimeSpend,
    required this.multiplier,
  });

  final String key;
  final String name;
  final num minLifetimeSpend;
  final num multiplier;
}

/// A key for a tier added by hand: `TIER_2`, `TIER_3`, never one in [taken].
String nextTierKey(Iterable<String> taken) {
  final used = taken.toSet();
  var n = used.length + 1;
  while (used.contains('TIER_$n')) {
    n++;
  }
  return 'TIER_$n';
}

/// `12.5` or `12` to a number, null when it is not one. Accepts commas.
num? parseNumber(String text) {
  final cleaned = text.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return num.tryParse(cleaned);
}
