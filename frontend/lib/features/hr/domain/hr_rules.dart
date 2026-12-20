/// Pure helpers for the Staff & shifts screens: weeks, labels, validation.
library;

import '../../accounting/data/accounting_models.dart' show dateToWire, wireToDate;
import '../data/hr_models.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The Monday of [d]'s week, as `YYYY-MM-DD`.
String mondayOfWire(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return dateToWire(day.subtract(Duration(days: day.weekday - 1)));
}

/// [wire] moved by [days] (calendar days, DST-safe). Returns [wire] when it is not a date.
String addDaysWire(String wire, int days) {
  final d = wireToDate(wire);
  if (d == null) return wire;
  return dateToWire(DateTime(d.year, d.month, d.day + days));
}

/// The seven dates of the week starting at [weekStart].
List<String> weekDatesOf(String weekStart) => [for (var i = 0; i < 7; i++) addDaysWire(weekStart, i)];

/// "17–23 Nov", or "28 Nov – 4 Dec" when the week crosses a month.
String weekRangeLabel(String weekStart) {
  final a = wireToDate(weekStart);
  final b = wireToDate(addDaysWire(weekStart, 6));
  if (a == null || b == null) return weekStart;
  if (a.month == b.month) return '${a.day}–${b.day} ${_months[b.month - 1]}';
  return '${a.day} ${_months[a.month - 1]} – ${b.day} ${_months[b.month - 1]}';
}

/// "Fri 21 Nov".
String hrDayTitle(String? wire) {
  final d = wireToDate(wire);
  return d == null ? '' : '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

/// "21 Nov".
String hrShortDate(String? wire) {
  final d = wireToDate(wire);
  return d == null ? '' : '${d.day} ${_months[d.month - 1]}';
}

/// "Mon" to "Sun" for a date.
String hrWeekdayShort(String wire) {
  final d = wireToDate(wire);
  return d == null ? '' : _weekdays[d.weekday - 1];
}

/// "21 Nov" for one day, "8–12 Dec" within a month, "28 Nov – 2 Dec" across months.
String hrDateRange(String from, String to) {
  if (from == to) return hrShortDate(from);
  final a = wireToDate(from);
  final b = wireToDate(to);
  if (a == null || b == null) return '$from – $to';
  if (a.month == b.month && a.year == b.year) return '${a.day}–${b.day} ${_months[b.month - 1]}';
  return '${hrShortDate(from)} – ${hrShortDate(to)}';
}

/// "19:00" as "7 pm", "16:30" as "4:30 pm", "00:00" as "12 am".
String timeLabel(String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final suffix = h < 12 ? 'am' : 'pm';
  return min == 0 ? '$h12 $suffix' : '$h12:${min.toString().padLeft(2, '0')} $suffix';
}

/// "4 pm–12 am".
String timeRangeLabel(String start, String end) => '${timeLabel(start)}–${timeLabel(end)}';

/// "6:52 pm" for an instant in local time.
String clockLabel(DateTime t) {
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h12:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}

/// "HH:mm" for an instant in local time.
String hhmmOf(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Whole hours when even: 46 → "46", 7.5 → "7.5".
String hoursText(double hours) =>
    hours == hours.roundToDouble() ? hours.toStringAsFixed(0) : hours.toStringAsFixed(1);

/// Minutes as hours for the Hours column: 2760 → "46", 2730 → "45.5".
String minutesAsHours(int minutes) => hoursText(minutes / 60);

/// "7 h 13 m", "6 h", "45 m".
String durationLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m m';
  return m == 0 ? '$h h' : '$h h $m m';
}

/// `HH:mm` parsed to minutes after midnight, or null when it is not a time.
int? parseHhmm(String text) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

/// `HH:mm` with a zero-padded hour, or null when [text] is not a time.
String? normaliseHhmm(String text) {
  final v = parseHhmm(text);
  if (v == null) return null;
  return '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';
}

/// True when the shift ends the next day (end is at or before start).
bool isOvernight(String start, String end) {
  final a = parseHhmm(start);
  final b = parseHhmm(end);
  return a != null && b != null && b <= a;
}

/// Scheduled minutes between two `HH:mm` times (overnight aware) minus the break.
int shiftMinutes(String start, String end, int breakMinutes) {
  final a = parseHhmm(start);
  final b = parseHhmm(end);
  if (a == null || b == null) return 0;
  var span = b - a;
  if (span <= 0) span += 24 * 60;
  final net = span - breakMinutes;
  return net < 0 ? 0 : net;
}

/// Display name of a role key: the configured name, else the key capitalised.
String roleName(HrConfig? config, String key) {
  final r = config?.role(key);
  if (r != null && r.name.isNotEmpty) return r.name;
  return key.isEmpty ? key : '${key[0].toUpperCase()}${key.substring(1)}';
}

/// A key for a new role or leave type made from its name: "Sous chef" → "sous_chef".
String keyFromName(String name) {
  final k = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  return k;
}

/// "1.2" for 1.2, "1" for 1.0.
String plainNumber(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

/// Labour cost percent with one decimal: 18.2 → "18.2".
String percentText(double v) => v.toStringAsFixed(1);

/// A week's first Monday before [weekStart].
String previousWeek(String weekStart) => addDaysWire(weekStart, -7);

/// Month bounds of [d] as `(first, last)` wire dates.
(String, String) monthBounds(DateTime d) =>
    (dateToWire(DateTime(d.year, d.month, 1)), dateToWire(DateTime(d.year, d.month + 1, 0)));

/// Null when [from] to [to] is a valid range, else `invalid` or `order`.
String? hrRangeProblem(String from, String to) {
  final a = wireToDate(from);
  final b = wireToDate(to);
  if (a == null || b == null || dateToWire(a) != from || dateToWire(b) != to) return 'invalid';
  if (b.isBefore(a)) return 'order';
  return null;
}

/// Tone group for an attendance status: ok, warn, bad or neutral.
enum HrTone { ok, warn, bad, neutral }

HrTone attendanceTone(String status) => switch (status) {
      HrAttStatus.onShift || HrAttStatus.done => HrTone.ok,
      HrAttStatus.late || HrAttStatus.onBreak => HrTone.warn,
      HrAttStatus.absent || HrAttStatus.missingClockOut => HrTone.bad,
      _ => HrTone.neutral,
    };

/// True when a shift's template colour is a dark fill (the Late pill on the board).
bool isSolidColor(String? color) => color == 'accent' || color == 'inverse';

/// The staff on [roster] without a shift on [date].
List<HrStaffRef> offOn(HrRoster roster, String date) =>
    [for (final r in roster.staff) if (r.onDate(date).isEmpty) r.staff];

/// Staff who get a WhatsApp on publish: consent on and a phone on file.
List<HrStaffProfile> notifiable(List<HrStaffProfile> profiles, HrRoster roster) {
  final rostered = {for (final r in roster.staff) if (r.shifts.isNotEmpty) r.staff.id};
  return [
    for (final p in profiles)
      if (p.active && p.whatsappConsent && rostered.contains(p.id) && (p.phone ?? '').isNotEmpty) p,
  ];
}

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "November 2026" when [from] to [to] is a whole month, else "1–15 Nov".
String periodLabel(String from, String to) {
  final a = wireToDate(from);
  final b = wireToDate(to);
  if (a == null || b == null) return '$from – $to';
  final (first, last) = monthBounds(a);
  if (from == first && to == last) return '${_monthNames[a.month - 1]} ${a.year}';
  return hrDateRange(from, to);
}

/// "5" for 17:00, "5:30" for 17:30: the hour on a 12-hour clock, no am/pm.
String shortHour(String hhmm) {
  final p = hhmm.split(':');
  final h = int.tryParse(p.first) ?? 0;
  final m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return m == 0 ? '$h12' : '$h12:${m.toString().padLeft(2, '0')}';
}

/// "5–1" for 17:00 to 01:00, as the roster blocks show it.
String shortTimeRange(String start, String end) => '${shortHour(start)}–${shortHour(end)}';

/// The four roles the roster colours shifts by.
enum HrRoleGroup { floor, bar, kitchen, manager }

/// The roster colour group of a staff role key.
HrRoleGroup roleGroupOf(String roleKey) {
  final k = roleKey.toLowerCase();
  if (k.contains('manager') || k.contains('owner') || k.contains('admin')) return HrRoleGroup.manager;
  if (k.contains('bar')) return HrRoleGroup.bar;
  if (k.contains('chef') || k.contains('kitchen') || k.contains('cook')) return HrRoleGroup.kitchen;
  return HrRoleGroup.floor;
}

/// Labour cost above this share of forecast sales is flagged on the roster.
const hrLabourWarnPercent = 23.0;

/// Labour cost as a percentage of forecast sales; null without a forecast.
double? labourPercent(String? cost, String? forecast) {
  final c = double.tryParse(cost ?? '');
  final f = double.tryParse(forecast ?? '');
  if (c == null || f == null || f <= 0) return null;
  return c / f * 100;
}
