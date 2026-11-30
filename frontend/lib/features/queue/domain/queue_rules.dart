/// Pure rules of the host desk: which actions each status allows, token form
/// validation and wait severity. No Flutter imports, so tests stay fast.
library;

import '../data/queue_models.dart';

/// Everything a row can offer the host.
enum QueueAction { call, recall, seat, hold, resume, noShow, cancel, edit, linkTab, print, messages }

/// Buttons shown on the row (board `QueueHost`): Call, Edit, Cancel while
/// waiting; Resume, Edit, Cancel on hold; Seat, Re-call, No-show once called.
List<QueueAction> primaryActions(String status) => switch (status) {
      QueueStatuses.waiting => const [QueueAction.call, QueueAction.edit, QueueAction.cancel],
      QueueStatuses.onHold => const [QueueAction.resume, QueueAction.edit, QueueAction.cancel],
      QueueStatuses.called => const [QueueAction.seat, QueueAction.recall, QueueAction.noShow],
      _ => const [],
    };

/// The row menu: what is left of the actions, plus Link tab, Print and
/// Messages. Closed entries only keep Messages.
List<QueueAction> menuActions(String status) => switch (status) {
      QueueStatuses.waiting => const [
          QueueAction.seat,
          QueueAction.hold,
          QueueAction.linkTab,
          QueueAction.print,
          QueueAction.messages,
        ],
      QueueStatuses.onHold => const [
          QueueAction.seat,
          QueueAction.linkTab,
          QueueAction.print,
          QueueAction.messages,
        ],
      QueueStatuses.called => const [
          QueueAction.hold,
          QueueAction.edit,
          QueueAction.cancel,
          QueueAction.linkTab,
          QueueAction.print,
          QueueAction.messages,
        ],
      _ => const [QueueAction.messages],
    };

/// Messages are readable with VIEW. Every other action needs EDIT.
bool actionNeedsEdit(QueueAction a) => a != QueueAction.messages;

/// How long a party has waited: under 20 minutes is fine, 20 to 29 is a
/// warning, 30 and more is late (board colours).
enum WaitSeverity { ok, warn, late }

WaitSeverity waitSeverity(int minutes) =>
    minutes >= 30 ? WaitSeverity.late : (minutes >= 20 ? WaitSeverity.warn : WaitSeverity.ok);

/// Server-side phone rules, mirrored (`normalisePhone`): strip spaces, dashes
/// and brackets; 10 digits is an Indian mobile; `+` or 11 to 15 digits is kept.
/// Returns E.164 or null.
String? normalisePhone(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\-().]'), '');
  if (cleaned.isEmpty) return null;
  final plus = cleaned.startsWith('+');
  final digits = plus ? cleaned.substring(1) : cleaned;
  if (!RegExp(r'^\d+$').hasMatch(digits)) return null;
  if (!plus && digits.length == 10) return '+91$digits';
  if (digits.length >= 11 && digits.length <= 15) return '+$digits';
  return null;
}

/// Digits typed, not counting a leading country code 91 with a plus: the
/// board says "8 digits entered" for "+91 98765 432".
int localDigitCount(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\-().]'), '');
  final digits = cleaned.replaceAll(RegExp(r'\D'), '');
  return cleaned.startsWith('+91') ? digits.length - 2 : digits.length;
}

/// What is wrong with the new-token form (the three errors of `MobileQueue`).
class TokenValidation {
  const TokenValidation({
    required this.nameMissing,
    required this.phoneInvalid,
    required this.phoneDigits,
    required this.consentMissing,
  });

  final bool nameMissing;
  final bool phoneInvalid;

  /// Digits typed so far, for "8 digits entered".
  final int phoneDigits;
  final bool consentMissing;

  int get errorCount => (nameMissing ? 1 : 0) + (phoneInvalid ? 1 : 0) + (consentMissing ? 1 : 0);
  bool get isValid => errorCount == 0;
}

/// Rules (PLAN 2.4 and D-12):
/// * the name is required;
/// * with WhatsApp consent ticked a valid number is required;
/// * a number without consent is not allowed (the server answers
///   `CONSENT_REQUIRED`);
/// * no number and no consent is a paper token and is fine.
TokenValidation validateToken({
  required String name,
  required String phone,
  required bool consent,
  bool editing = false,
}) {
  final trimmed = phone.trim();
  final hasPhone = trimmed.isNotEmpty;
  final valid = normalisePhone(trimmed) != null;
  return TokenValidation(
    nameMissing: name.trim().isEmpty,
    // Editing keeps the saved number when the field stays empty.
    phoneInvalid: hasPhone ? !valid : (consent && !editing),
    phoneDigits: localDigitCount(trimmed),
    consentMissing: !editing && hasPhone && !consent,
  );
}

/// The party-size pill row shows 1 to 5 and "6+". Anything above 5 selects it.
int pillOf(int partySize) => partySize > 5 ? 6 : partySize;

/// Parties ahead in the same group: active entries of [group] ahead of a new
/// token. Used for the position hint on the form.
int aheadInGroup(Iterable<QueueEntry> active, String group) =>
    active.where((e) => e.isActive && e.group == group).length;
