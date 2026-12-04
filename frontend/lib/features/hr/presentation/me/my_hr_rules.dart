/// Pure rules of the staff app: clock actions by state, leave validation and
/// the small formatting helpers. No widgets, so the unit tests need none.
library;

import '../../data/my_hr_repository.dart';

// --- Clock ------------------------------------------------------------------

/// Where a staff member stands in IN, (BREAK_START, BREAK_END)*, OUT.
enum ClockPhase { notIn, working, onBreak }

/// The phase today's attendance says. Done, absent and not yet in all mean
/// "not in": the next valid action is IN.
ClockPhase clockPhaseOf(MyToday today) {
  if (today.clockedInAt == null) return ClockPhase.notIn;
  switch (today.status) {
    case AttendanceStatuses.done:
    case AttendanceStatuses.absent:
      return ClockPhase.notIn;
    case AttendanceStatuses.onBreak:
      return ClockPhase.onBreak;
  }
  return today.onBreak ? ClockPhase.onBreak : ClockPhase.working;
}

/// The actions that are valid in [phase], in display order.
List<String> clockActionsFor(ClockPhase phase) => switch (phase) {
      ClockPhase.notIn => const [ClockAction.clockIn],
      ClockPhase.working => const [ClockAction.breakStart, ClockAction.clockOut],
      ClockPhase.onBreak => const [ClockAction.breakEnd],
    };

// --- Leave ------------------------------------------------------------------

enum LeaveProblem { typeMissing, fromMissing, invalidDate, rangeInvalid, halfDayRange, insufficient }

/// Inclusive calendar days of a request; 0.5 for a half day.
double leaveDaysOf(DateTime from, DateTime to, {bool halfDay = false}) {
  if (halfDay) return 0.5;
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return (b.difference(a).inDays + 1).toDouble();
}

/// What is wrong with the leave form, or null when it can be sent.
/// [fromText] and [toText] are `YYYY-MM-DD`; an empty [toText] means the same
/// day as [fromText]. The balance check skips unpaid types and unknown types.
LeaveProblem? validateLeave({
  required String? typeKey,
  required String fromText,
  required String toText,
  required bool halfDay,
  required List<MyLeaveBalance> balances,
}) {
  if (typeKey == null || typeKey.isEmpty) return LeaveProblem.typeMissing;
  if (fromText.trim().isEmpty) return LeaveProblem.fromMissing;
  final from = parseStrictDate(fromText);
  final to = toText.trim().isEmpty ? from : parseStrictDate(toText);
  if (from == null || to == null) return LeaveProblem.invalidDate;
  if (to.isBefore(from)) return LeaveProblem.rangeInvalid;
  if (halfDay && to != from) return LeaveProblem.halfDayRange;
  final balance = balances.where((b) => b.typeKey == typeKey).firstOrNull;
  if (balance != null && balance.paid && leaveDaysOf(from, to, halfDay: halfDay) > balance.available) {
    return LeaveProblem.insufficient;
  }
  return null;
}

/// `YYYY-MM-DD` that is a real calendar date, else null.
DateTime? parseStrictDate(String text) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  if (date.year != y || date.month != mo || date.day != d) return null;
  return date;
}

// --- Formatting -------------------------------------------------------------

/// "7:00 pm" from outlet-local `HH:mm`. With [short], whole hours drop the
/// minutes ("7 pm"). Unparseable text comes back unchanged.
String formatHm(String hhmm, {bool short = false}) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final suffix = h < 12 ? 'am' : 'pm';
  if (short && min == 0) return '$h12 $suffix';
  return '$h12:${m.group(2)} $suffix';
}

/// Hours and minutes of a duration in minutes.
({int hours, int minutes}) splitMinutes(int total) {
  final t = total < 0 ? 0 : total;
  return (hours: t ~/ 60, minutes: t % 60);
}

/// Leave days as text: whole numbers without ".0", halves with ".5".
String formatDays(double days) =>
    days == days.roundToDouble() ? days.round().toString() : days.toStringAsFixed(1);
