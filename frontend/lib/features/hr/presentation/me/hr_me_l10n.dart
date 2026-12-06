import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../../core/auth/api_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/my_hr_repository.dart';
import 'my_hr_rules.dart';

/// Every staff-app string comes from the ARB files (`hr_me_` keys).
extension HrMeL10nContext on BuildContext {
  AppLocalizations get hrMeL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error of the staff app or the clock. [now] is
/// only for tests of the lockout countdown.
String hrMeErrorMessage(AppLocalizations l, Object error, {DateTime? now}) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.hr_me_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.hr_me_err_network;
  switch (e.code) {
    case 'INSUFFICIENT_BALANCE':
      return l.hr_me_err_insufficient;
    case 'LEAVE_OVERLAP':
      return l.hr_me_err_overlap;
    case 'PIN_AMBIGUOUS':
      return l.hr_me_clock_ambiguous;
    case 'CLOCK_SEQUENCE':
      return l.hr_me_err_sequence;
    case 'PIN_INVALID':
      final left = e.intDetail('attemptsLeft');
      return left == null ? l.hr_me_err_pin_invalid : l.hr_me_err_pin_attempts(left);
    case 'PIN_LOCKED':
      final until = DateTime.tryParse(e.stringDetail('lockedUntil') ?? '')?.toLocal();
      if (until == null) return l.hr_me_err_pin_locked_plain;
      final seconds = until.difference(now ?? DateTime.now()).inSeconds;
      final minutes = seconds <= 0 ? 1 : (seconds / 60).ceil();
      return l.hr_me_err_pin_locked(minutes);
  }
  if (e.status == 403) return l.hr_me_err_forbidden;
  return e.message.isEmpty ? l.hr_me_err_generic : e.message;
}

/// True for 409 PIN_AMBIGUOUS: the PIN matched more than one person.
bool hrMeIsPinAmbiguous(Object error) => error is ApiError && error.code == 'PIN_AMBIGUOUS';

/// The people a PIN_AMBIGUOUS answer offers (`details.candidates`).
List<Colleague> hrMeCandidates(Object error) {
  if (error is! ApiError) return const [];
  final raw = error.details?['candidates'];
  if (raw is! List) return const [];
  return [for (final c in raw) if (c is Map) Colleague.fromJson(Map<String, dynamic>.from(c))];
}

/// True when [error] says the account is locked out of PIN entry.
bool hrMeIsPinLocked(Object error) => error is ApiError && error.code == 'PIN_LOCKED';

/// The `lockedUntil` instant of a PIN_LOCKED error, in local time.
DateTime? hrMeLockedUntil(Object error) {
  if (error is! ApiError) return null;
  return DateTime.tryParse(error.stringDetail('lockedUntil') ?? '')?.toLocal();
}

/// True for a PIN problem, which belongs under the PIN pad rather than in a banner.
bool hrMeIsPinError(Object error) =>
    error is ApiError && (error.code == 'PIN_INVALID' || error.code == 'PIN_LOCKED');

/// "Sat 21" for a `YYYY-MM-DD` date. The weekday comes from the date itself.
String hrMeDayLabel(AppLocalizations l, String wireDate) {
  final d = hrWireToDate(wireDate);
  if (d == null) return wireDate;
  return '${hrMeWeekday(l, d.weekday)} ${d.day}';
}

String hrMeWeekday(AppLocalizations l, int weekday) => switch (weekday) {
      1 => l.hr_me_wd_1,
      2 => l.hr_me_wd_2,
      3 => l.hr_me_wd_3,
      4 => l.hr_me_wd_4,
      5 => l.hr_me_wd_5,
      6 => l.hr_me_wd_6,
      _ => l.hr_me_wd_7,
    };

/// "1 day" or "6 days" (half days read "0.5 days").
String hrMeDays(AppLocalizations l, double days) =>
    days == 1 ? l.hr_me_days_one : l.hr_me_days_other(formatDays(days));

/// "7 pm – 2 am" for a shift.
String hrMeShiftRange(AppLocalizations l, MyShift s, {bool short = true}) =>
    l.hr_me_time_range(formatHm(s.startTime, short: short), formatHm(s.endTime, short: short));

/// "Sat 21 · Late" (or the day alone when the shift has no template).
String hrMeDayShift(AppLocalizations l, MyShift s) {
  final day = hrMeDayLabel(l, s.date);
  final name = s.templateName;
  return name == null ? day : l.hr_me_day_shift(day, name);
}

/// "Worked 6 h 43 m" part: "6 h 43 m", or "43 m" under an hour.
String hrMeWorked(AppLocalizations l, int minutes) {
  final p = splitMinutes(minutes);
  return p.hours == 0 ? l.hr_me_worked_m(p.minutes) : l.hr_me_worked_hm(p.hours, p.minutes);
}

/// Label of a leave type: the server name, or the key when it has none.
String hrMeLeaveTypeLabel(MyLeaveBalance? b, String typeKey) {
  final name = b?.name ?? '';
  if (name.isNotEmpty) return name;
  return typeKey.isEmpty ? typeKey : typeKey[0].toUpperCase() + typeKey.substring(1);
}

/// Label of a clock action.
String hrMeActionLabel(AppLocalizations l, String action) => switch (action) {
      ClockAction.clockIn => l.hr_me_action_in,
      ClockAction.breakStart => l.hr_me_action_break_start,
      ClockAction.breakEnd => l.hr_me_action_break_end,
      _ => l.hr_me_action_out,
    };

/// The toast after a clock action: "On time" or "Late 14 min" for IN, the
/// worked time for OUT.
String hrMeClockToast(AppLocalizations l, ClockResult r) {
  final name = r.staffName.isEmpty ? '' : r.staffName;
  switch (r.action) {
    case ClockAction.clockIn:
      return r.isLate ? l.hr_me_toast_in_late(name, r.lateMinutes) : l.hr_me_toast_in_ok(name);
    case ClockAction.breakStart:
      return l.hr_me_toast_break_start(name);
    case ClockAction.breakEnd:
      return l.hr_me_toast_break_end(name);
    default:
      return l.hr_me_toast_out(name, hrMeWorked(l, r.workedMinutes));
  }
}
